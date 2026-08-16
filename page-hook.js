(() => {
  if (window.__streamPulseHooked) return;
  window.__streamPulseHooked = true;
  const NativePC = window.RTCPeerConnection;
  if (!NativePC) return;
  const peers = new Set();
  const previous = new WeakMap();
  const videoPrevious = new WeakMap();

  function readVisibleVideo() {
    if (localStorage.getItem("streamPulseTab") !== "receiver") return null;
    const videos = [...document.querySelectorAll("video")]
      .filter(video => video.videoWidth > 0 && video.videoHeight > 0 && !video.paused && !video.ended)
      .sort((a, b) => (b.clientWidth * b.clientHeight) - (a.clientWidth * a.clientHeight));
    const video = videos[0];
    if (!video) return null;
    const quality = typeof video.getVideoPlaybackQuality === "function" ? video.getVideoPlaybackQuality() : null;
    const now = performance.now();
    const total = Number(quality?.totalVideoFrames || video.webkitDecodedFrameCount || 0);
    const droppedTotal = Number(quality?.droppedVideoFrames || video.webkitDroppedFrameCount || 0);
    const old = videoPrevious.get(video) || { now, total, droppedTotal, currentTime: video.currentTime, freezeCount: 0, blackTicks: 0, canvas: null };
    const elapsed = Math.max((now - old.now) / 1000, .1);
    const decodedDelta = Math.max(0, total - old.total);
    const droppedDelta = Math.max(0, droppedTotal - old.droppedTotal);
    const timeAdvanced = video.currentTime > old.currentTime + .01;
    const frozen = video.readyState >= 2 && !timeAdvanced && elapsed >= .8;
    const freezeCount = old.freezeCount + (frozen ? 1 : 0);
    let blackSampleAvailable=false,darkRatio=0,meanBrightness=0,canvas=old.canvas;
    try {
      canvas=canvas||document.createElement("canvas");canvas.width=32;canvas.height=18;
      const context=canvas.getContext("2d",{willReadFrequently:true});context.drawImage(video,0,0,32,18);
      const pixels=context.getImageData(0,0,32,18).data;let dark=0,totalLight=0,count=0;
      for(let i=0;i<pixels.length;i+=4){const light=.2126*pixels[i]+.7152*pixels[i+1]+.0722*pixels[i+2];totalLight+=light;if(light<18)dark++;count++}
      darkRatio=count?dark/count:0;meanBrightness=count?totalLight/count:0;blackSampleAvailable=true;
    } catch {}
    const rawBlack=blackSampleAvailable&&darkRatio>=.97&&meanBrightness<12;
    const blackTicks=rawBlack?(old.blackTicks||0)+1:0;
    videoPrevious.set(video, { now, total, droppedTotal, currentTime: video.currentTime, freezeCount, blackTicks, canvas });
    return {
      detected: true,
      mediaFallback: true,
      state: "connected",
      bytesIn: 0,
      bitrateIn: 0,
      decodeFps: Math.max(0, Math.round(decodedDelta / elapsed)),
      framesDecoded: total,
      framesDropped: droppedTotal,
      framesDroppedDelta: droppedDelta,
      freezeCount,
      freezeDelta: frozen ? 1 : 0,
      blackSampleAvailable,
      blackFrameWarning: blackTicks >= 2,
      blackFrameDetected: blackTicks >= 3,
      blackFrameTicks: blackTicks,
      darkRatio,
      meanBrightness,
      width: video.videoWidth,
      height: video.videoHeight,
      connectionType: "Video visible",
      codec: "",
      peers: 0
    };
  }

  function WrappedPC(...args) {
    const pc = new NativePC(...args);
    peers.add(pc);
    pc.addEventListener("connectionstatechange", () => {
      if (["closed", "failed"].includes(pc.connectionState)) peers.delete(pc);
    });
    return pc;
  }
  WrappedPC.prototype = NativePC.prototype;
  Object.setPrototypeOf(WrappedPC, NativePC);
  window.RTCPeerConnection = WrappedPC;
  if (window.webkitRTCPeerConnection) window.webkitRTCPeerConnection = WrappedPC;

  const num = (v) => Number.isFinite(v) ? v : 0;
  async function readPeer(pc) {
    const report = await pc.getStats();
    const now = performance.now();
    const old = previous.get(pc) || { time:now, bytesOut:0, bytesIn:0, framesOut:0, framesIn:0, framesDropped:0, packetsSent:0, packetsReceived:0, packetsLost:0, encodeTime:0, qpSum:0, keyFrames:0, retransmitted:0, pli:0, nack:0, fir:0, inboundPli:0, inboundNack:0, inboundFir:0, sendDelay:0, jitterBufferDelay:0, jitterEmitted:0, freezeCount:0 };
    const out = { bytesOut:0, bytesIn:0, packetsSent:0, packetsReceived:0, packetsLost:0, remotePacketsLost:0, remoteFractionLost:0, framesEncoded:0, framesDecoded:0, framesDropped:0, pli:0, nack:0, fir:0, inboundPli:0, inboundNack:0, inboundFir:0, keyFramesEncoded:0, retransmittedPacketsSent:0, totalEncodeTime:0, qpSum:0, totalPacketSendDelay:0, targetBitrate:0, jitterBufferDelay:0, jitterBufferEmittedCount:0, freezeCount:0, totalFreezesDuration:0, width:0, height:0, fps:0, jitter:0, rtt:0, availableOut:0, connectionType:"Desconocida", codec:"", qualityLimitation:"none", state:pc.connectionState };
    const byId = new Map(); report.forEach(s => byId.set(s.id, s));
    report.forEach(s => {
      if (s.type === "outbound-rtp" && s.kind === "video" && !s.isRemote) {
        out.bytesOut += num(s.bytesSent); out.packetsSent += num(s.packetsSent); out.framesEncoded += num(s.framesEncoded);
        out.pli += num(s.pliCount); out.nack += num(s.nackCount); out.fir += num(s.firCount);
        out.keyFramesEncoded += num(s.keyFramesEncoded); out.retransmittedPacketsSent += num(s.retransmittedPacketsSent);
        out.totalEncodeTime += num(s.totalEncodeTime); out.qpSum += num(s.qpSum); out.totalPacketSendDelay += num(s.totalPacketSendDelay); out.targetBitrate += num(s.targetBitrate);
        if (s.qualityLimitationReason) out.qualityLimitation = s.qualityLimitationReason;
        out.width = Math.max(out.width, num(s.frameWidth)); out.height = Math.max(out.height, num(s.frameHeight));
        const codec = byId.get(s.codecId); if (codec?.mimeType) out.codec = codec.mimeType.replace("video/", "").toUpperCase();
      }
      if (s.type === "remote-inbound-rtp" && s.kind === "video") {
        out.remotePacketsLost += num(s.packetsLost); out.remoteFractionLost = Math.max(out.remoteFractionLost, num(s.fractionLost));
        out.rtt = Math.max(out.rtt, num(s.roundTripTime) * 1000);
      }
      if (s.type === "inbound-rtp" && s.kind === "video" && !s.isRemote) {
        out.bytesIn += num(s.bytesReceived); out.packetsReceived += num(s.packetsReceived); out.packetsLost += num(s.packetsLost);
        out.framesDecoded += num(s.framesDecoded); out.framesDropped += num(s.framesDropped); out.jitter = Math.max(out.jitter, num(s.jitter) * 1000);
        out.pli += num(s.pliCount); out.nack += num(s.nackCount); out.fir += num(s.firCount);
        out.inboundPli += num(s.pliCount); out.inboundNack += num(s.nackCount); out.inboundFir += num(s.firCount);
        out.jitterBufferDelay += num(s.jitterBufferDelay); out.jitterBufferEmittedCount += num(s.jitterBufferEmittedCount);
        out.freezeCount += num(s.freezeCount); out.totalFreezesDuration += num(s.totalFreezesDuration);
      }
      if ((s.type === "candidate-pair" || s.type === "transport") && (s.nominated || s.selectedCandidatePairId)) {
        const pair = s.type === "transport" ? byId.get(s.selectedCandidatePairId) : s;
        if (pair) {
          out.rtt = Math.max(out.rtt, num(pair.currentRoundTripTime) * 1000);
          out.availableOut = Math.max(out.availableOut, num(pair.availableOutgoingBitrate));
          const local = byId.get(pair.localCandidateId);
          if (local) out.connectionType = local.networkType || local.candidateType || "Conexión local";
        }
      }
    });
    const elapsed = Math.max((now - old.time) / 1000, .1);
    out.bitrateOut = Math.max(0, (out.bytesOut - old.bytesOut) * 8 / elapsed);
    out.bitrateIn = Math.max(0, (out.bytesIn - old.bytesIn) * 8 / elapsed);
    const frameDelta=Math.max(0,out.framesEncoded-old.framesOut),packetDelta=Math.max(0,out.packetsSent-old.packetsSent);
    out.fps = Math.max(0, Math.round(frameDelta / elapsed));
    const decodedDelta=Math.max(0,out.framesDecoded-old.framesIn),receivedDelta=Math.max(0,out.packetsReceived-old.packetsReceived),lostDelta=Math.max(0,out.packetsLost-old.packetsLost),droppedDelta=Math.max(0,out.framesDropped-old.framesDropped),emittedDelta=Math.max(0,out.jitterBufferEmittedCount-old.jitterEmitted);
    out.decodeFps=Math.max(0,Math.round(decodedDelta/elapsed)); out.recentLossPct=(receivedDelta+lostDelta)?lostDelta*100/(receivedDelta+lostDelta):0; out.framesDroppedDelta=droppedDelta;
    out.jitterBufferMs=emittedDelta?Math.max(0,(out.jitterBufferDelay-old.jitterBufferDelay)*1000/emittedDelta):0; out.freezeDelta=Math.max(0,out.freezeCount-old.freezeCount);
    out.inboundPliPerMin=Math.max(0,(out.inboundPli-old.inboundPli)*60/elapsed); out.inboundNackPerMin=Math.max(0,(out.inboundNack-old.inboundNack)*60/elapsed); out.inboundFirPerMin=Math.max(0,(out.inboundFir-old.inboundFir)*60/elapsed);
    out.encodeMsPerFrame = frameDelta ? Math.max(0,(out.totalEncodeTime-old.encodeTime)*1000/frameDelta) : 0;
    out.qpPerFrame = frameDelta ? Math.max(0,(out.qpSum-old.qpSum)/frameDelta) : 0;
    out.sendDelayMsPerPacket = packetDelta ? Math.max(0,(out.totalPacketSendDelay-old.sendDelay)*1000/packetDelta) : 0;
    out.keyFramesPerMin = Math.max(0,(out.keyFramesEncoded-old.keyFrames)*60/elapsed);
    out.retransmitsPerMin = Math.max(0,(out.retransmittedPacketsSent-old.retransmitted)*60/elapsed);
    out.pliPerMin = Math.max(0,(out.pli-old.pli)*60/elapsed); out.nackPerMin = Math.max(0,(out.nack-old.nack)*60/elapsed); out.firPerMin = Math.max(0,(out.fir-old.fir)*60/elapsed);
    out.bandwidthHeadroom = out.bitrateOut>0&&out.availableOut>0 ? out.availableOut/out.bitrateOut : 0;
    previous.set(pc, { time:now, bytesOut:out.bytesOut, bytesIn:out.bytesIn, framesOut:out.framesEncoded, framesIn:out.framesDecoded, framesDropped:out.framesDropped, packetsSent:out.packetsSent, packetsReceived:out.packetsReceived, packetsLost:out.packetsLost, encodeTime:out.totalEncodeTime, qpSum:out.qpSum, keyFrames:out.keyFramesEncoded, retransmitted:out.retransmittedPacketsSent, pli:out.pli, nack:out.nack, fir:out.fir, inboundPli:out.inboundPli, inboundNack:out.inboundNack, inboundFir:out.inboundFir, sendDelay:out.totalPacketSendDelay, jitterBufferDelay:out.jitterBufferDelay, jitterEmitted:out.jitterBufferEmittedCount, freezeCount:out.freezeCount });
    return out;
  }

  setInterval(async () => {
    const active = [...peers].filter(p => p.connectionState !== "closed");
    if (!active.length) {
      const visibleVideo = readVisibleVideo();
      window.postMessage({ source:"stream-pulse", type:"stats", payload:visibleVideo || { detected:false } }, "*"); return;
    }
    try {
      const visibleVideo = readVisibleVideo();
      const rows = await Promise.all(active.map(readPeer));
      const total = rows.reduce((a, r) => { Object.keys(r).forEach(k => { if (typeof r[k] === "number") a[k] = (a[k] || 0) + r[k]; }); return a; }, {});
      const primary = rows.sort((a,b) => Math.max(b.bitrateOut,b.bitrateIn)-Math.max(a.bitrateOut,a.bitrateIn))[0];
      window.postMessage({ source:"stream-pulse", type:"stats", payload:{ ...total, detected:true, peers:rows.length, state:primary.state, connectionType:primary.connectionType, codec:primary.codec, width:primary.width, height:primary.height, fps:primary.fps, rtt:primary.rtt, jitter:primary.jitter, availableOut:primary.availableOut, blackSampleAvailable:visibleVideo?.blackSampleAvailable||false, blackFrameWarning:visibleVideo?.blackFrameWarning||false, blackFrameDetected:visibleVideo?.blackFrameDetected||false, blackFrameTicks:visibleVideo?.blackFrameTicks||0, darkRatio:visibleVideo?.darkRatio||0, meanBrightness:visibleVideo?.meanBrightness||0 } }, "*");
    } catch (error) { window.postMessage({ source:"stream-pulse", type:"error", payload:String(error) }, "*"); }
  }, 1000);
})();
