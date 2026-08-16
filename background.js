const tabStats = new Map();
const tabStreaming = new Map();
let previousCpu = null;
let latestSystem = null;

const forwardHealth = (payload,streamStarted=false) => {
  if (!payload?.detected) return;
  const sent=payload.packetsSent||0,lost=payload.packetsLost||0,loss=sent+lost?lost/(sent+lost)*100:0;
  const problems=[];let severity=0;
  const flag=(level,text)=>{severity=Math.max(severity,level);problems.push(text)};
  if(payload.fps<5)flag(2,"La salida de cuadros esta detenida o casi detenida");else if(payload.fps<20)flag(1,"La fluidez del video esta reducida");
  if((payload.bitrateOut||0)<100000)flag(2,"La subida de video es insuficiente");else if((payload.bitrateOut||0)<400000)flag(1,"La subida de video esta baja");
  if(payload.rtt>300)flag(2,"La latencia es critica");else if(payload.rtt>150)flag(1,"La latencia esta elevada");
  if(loss>=3)flag(2,"La perdida de paquetes es critica");else if(loss>=1)flag(1,"La perdida de paquetes esta elevada");
  if(payload.encodeMsPerFrame>28)flag(2,"La codificacion esta saturada");else if(payload.encodeMsPerFrame>20)flag(1,"La codificacion esta aumentando");
  if(payload.bandwidthHeadroom>0&&payload.bandwidthHeadroom<1.15)flag(2,"No queda margen de red");else if(payload.bandwidthHeadroom>0&&payload.bandwidthHeadroom<1.5)flag(1,"El margen de red esta disminuyendo");
  if(payload.nackPerMin>120||payload.retransmitsPerMin>120)flag(2,"Hay demasiadas recuperaciones de paquetes");else if(payload.nackPerMin>30||payload.retransmitsPerMin>30)flag(1,"Aumentaron las recuperaciones de paquetes");
  const cpu=Number(latestSystem?.cpuPercent||0),ram=latestSystem?.ramTotal?latestSystem.ramUsed/latestSystem.ramTotal*100:0;
  if(cpu>90)flag(2,"La CPU esta saturada");else if(cpu>75)flag(1,"La CPU esta alta");
  if(ram>92)flag(2,"La memoria esta en nivel critico");else if(ram>80)flag(1,"La memoria esta alta");
  fetch("http://127.0.0.1:43781/health",{method:"POST",headers:{"Content-Type":"text/plain;charset=UTF-8"},body:JSON.stringify({level:severity===2?"red":severity===1?"yellow":"green",reasons:problems.join(" | ")||"Indicadores dentro de rango",rating:"Evaluacion WebRTC en directo",streamStarted,time:Date.now()}),cache:"no-store"}).catch(()=>{});
};

chrome.runtime.onMessage.addListener((message, sender, sendResponse) => {
  if (message?.type === "SP_RTC_STATS" && sender.tab) {
    const tabId=sender.tab.id,frameId=sender.frameId??0,now=Date.now(),frames=tabStats.get(tabId)||new Map();
    frames.set(frameId,{...message.payload,receivedAt:now,frameId});tabStats.set(tabId,frames);
    for(const [id,row] of frames) if(now-row.receivedAt>8000) frames.delete(id);
    const active=[...frames.values()].filter(row=>row.detected).sort((a,b)=>Math.max(b.bitrateIn||0,b.bitrateOut||0)-Math.max(a.bitrateIn||0,a.bitrateOut||0));
    const payload=active[0]||{detected:false,receivedAt:now};
    const wasStreaming=tabStreaming.get(tabId)||false,streamStarted=!!payload.detected&&!wasStreaming;
    tabStreaming.set(tabId,!!payload.detected);
    chrome.tabs.sendMessage(tabId,{type:"SP_RENDER_STATS",payload}).catch(()=>{});
    forwardHealth(payload,streamStarted);
    return;
  }
  if (message?.type === "SP_GET_SYSTEM") {
    Promise.all([
      chrome.system.cpu.getInfo(),
      chrome.system.memory.getInfo(),
      fetch("http://127.0.0.1:43781/stats", { cache: "no-store" }).then(r => r.ok ? r.json() : null).catch(() => null)
    ]).then(([cpu, memory, windows]) => {
      const totals = cpu.processors.reduce((a, p) => ({ total: a.total + p.usage.total, idle: a.idle + p.usage.idle }), { total: 0, idle: 0 });
      let cpuPercent = null;
      if (previousCpu) {
        const totalDelta = totals.total - previousCpu.total;
        const idleDelta = totals.idle - previousCpu.idle;
        if (totalDelta > 0) cpuPercent = Math.round((1 - idleDelta / totalDelta) * 100);
      }
      previousCpu = totals;
      const payload = {
        cpuPercent,
        cpuModel: cpu.modelName,
        cpuCores: cpu.numOfProcessors,
        ramTotal: memory.capacity,
        ramUsed: memory.capacity - memory.availableCapacity,
        windows
      };
      latestSystem = payload;
      sendResponse(payload);
      if (sender.tab) chrome.tabs.sendMessage(sender.tab.id, { type:"SP_SYSTEM_STATS", payload }).catch(() => {});
    }).catch(() => sendResponse(null));
    return true;
  }
  if (message?.type === "SP_HEALTH_STATUS" && sender.tab) {
    fetch("http://127.0.0.1:43781/health", {
      method: "POST",
      headers: { "Content-Type": "text/plain;charset=UTF-8" },
      body: JSON.stringify(message.payload),
      cache: "no-store"
    }).catch(() => {});
    return;
  }
  if (message?.type === "SP_RECEIVER_ALERT" && sender.tab) {
    fetch("http://127.0.0.1:43781/receiver-alert", {
      method: "POST",
      headers: { "Content-Type": "text/plain;charset=UTF-8" },
      body: JSON.stringify(message.payload || {}),
      cache: "no-store"
    }).then(r=>r.json()).then(sendResponse).catch(error=>sendResponse({ok:false,error:String(error)}));
    return true;
  }
  if (["SP_GET_NOTIFICATION_CONFIG","SP_SAVE_NOTIFICATION_CONFIG","SP_TEST_NOTIFICATION"].includes(message?.type)) {
    const route=message.type==="SP_GET_NOTIFICATION_CONFIG"?"config":message.type==="SP_SAVE_NOTIFICATION_CONFIG"?"config":"test";
    const method=message.type==="SP_GET_NOTIFICATION_CONFIG"?"GET":"POST";
    fetch(`http://127.0.0.1:43781/${route}`,{
      method,
      headers:{"Content-Type":"text/plain;charset=UTF-8"},
      body:method==="POST"?JSON.stringify(message.payload||{}):undefined,
      cache:"no-store"
    }).then(r=>r.json()).then(sendResponse).catch(error=>sendResponse({ok:false,error:String(error)}));
    return true;
  }
});

chrome.tabs.onRemoved.addListener((tabId) => {tabStats.delete(tabId);tabStreaming.delete(tabId)});
