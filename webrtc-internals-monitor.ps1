$ErrorActionPreference = 'SilentlyContinue'
$debugPort = 9222
$streamPulseDir = Join-Path $env:LOCALAPPDATA 'StreamPulse'
$statsFile = Join-Path $streamPulseDir 'webrtc-internals-stats.json'
New-Item -ItemType Directory -Force -Path $streamPulseDir | Out-Null

function Send-Cdp($socket, $id, $method, $params) {
  $payload = @{ id=$id; method=$method; params=$params } | ConvertTo-Json -Depth 8 -Compress
  $bytes = [Text.Encoding]::UTF8.GetBytes($payload)
  $segment = [ArraySegment[byte]]::new($bytes)
  $socket.SendAsync($segment,[Net.WebSockets.WebSocketMessageType]::Text,$true,[Threading.CancellationToken]::None).GetAwaiter().GetResult() | Out-Null
}

function Receive-Cdp($socket) {
  $buffer = New-Object byte[] 1048576
  $memory = [IO.MemoryStream]::new()
  do {
    $segment = [ArraySegment[byte]]::new($buffer)
    $result = $socket.ReceiveAsync($segment,[Threading.CancellationToken]::None).GetAwaiter().GetResult()
    if ($result.Count -gt 0) { $memory.Write($buffer,0,$result.Count) }
  } until ($result.EndOfMessage -or $result.MessageType -eq [Net.WebSockets.WebSocketMessageType]::Close)
  [Text.Encoding]::UTF8.GetString($memory.ToArray()) | ConvertFrom-Json
}

$expression = @'
(() => {
  const number = value => {
    if (typeof value === 'number') return value;
    const parsed = Number(String(value ?? '').replace(/,/g, ''));
    return Number.isFinite(parsed) ? parsed : 0;
  };
  const reports = [];
  for (const table of document.querySelectorAll('table')) {
    const row = {};
    for (const tr of table.rows) {
      const cells = [...tr.cells].map(cell => cell.textContent.trim());
      if (cells.length >= 2) row[cells[0]] = cells[1];
    }
    const type = String(row.type || '').toLowerCase();
    const kind = String(row.kind || row.mediaType || '').toLowerCase();
    if (type === 'inbound-rtp' && kind === 'video') reports.push(row);
  }
  const sum = key => reports.reduce((total,row) => total + number(row[key]), 0);
  const max = key => reports.reduce((value,row) => Math.max(value,number(row[key])), 0);
  return {
    detected: reports.length > 0,
    reports: reports.length,
    bytesReceived: sum('bytesReceived'), packetsReceived: sum('packetsReceived'), packetsLost: sum('packetsLost'),
    framesDecoded: sum('framesDecoded'), framesDropped: sum('framesDropped'),
    jitter: max('jitter'), jitterBufferDelay: sum('jitterBufferDelay'), jitterBufferEmittedCount: sum('jitterBufferEmittedCount'),
    pliCount: sum('pliCount'), nackCount: sum('nackCount'), firCount: sum('firCount'), freezeCount: sum('freezeCount'),
    width: max('frameWidth'), height: max('frameHeight'),
    codec: reports.map(row => row.codecId || '').filter(Boolean).join(', '),
    time: Date.now()
  };
})()
'@

$previous = $null
while ($true) {
  try {
    $targets = Invoke-RestMethod "http://127.0.0.1:$debugPort/json/list" -TimeoutSec 2
    $target = $targets | Where-Object { $_.url -match '^(brave|chrome)://webrtc-internals' } | Select-Object -First 1
    if (-not $target) {
      @{ detected=$false; source='webrtc-internals'; status='waiting-for-internals'; time=[DateTimeOffset]::Now.ToUnixTimeMilliseconds() } | ConvertTo-Json -Compress | Set-Content -LiteralPath $statsFile -Encoding UTF8
      Start-Sleep -Seconds 2; continue
    }
    $socket = [Net.WebSockets.ClientWebSocket]::new()
    $socket.ConnectAsync([Uri]$target.webSocketDebuggerUrl,[Threading.CancellationToken]::None).GetAwaiter().GetResult()
    $id = 1
    while ($socket.State -eq [Net.WebSockets.WebSocketState]::Open) {
      Send-Cdp $socket $id 'Runtime.evaluate' @{ expression=$expression; returnByValue=$true; awaitPromise=$true }
      do { $reply = Receive-Cdp $socket } until ($reply.id -eq $id)
      $current = $reply.result.result.value
      if ($current -and $current.detected) {
        $elapsed = if ($previous) { [math]::Max(($current.time-$previous.time)/1000,0.2) } else { 1 }
        $receivedDelta = if ($previous) { [math]::Max(0,$current.packetsReceived-$previous.packetsReceived) } else { 0 }
        $lostDelta = if ($previous) { [math]::Max(0,$current.packetsLost-$previous.packetsLost) } else { 0 }
        $emittedDelta = if ($previous) { [math]::Max(0,$current.jitterBufferEmittedCount-$previous.jitterBufferEmittedCount) } else { 0 }
        $normalized = [ordered]@{
          detected=$true; source='webrtc-internals'; bytesIn=$current.bytesReceived
          bitrateIn=if($previous){[math]::Max(0,($current.bytesReceived-$previous.bytesReceived)*8/$elapsed)}else{0}
          packetsReceived=$current.packetsReceived; packetsLost=$current.packetsLost
          recentLossPct=if(($receivedDelta+$lostDelta)-gt 0){100*$lostDelta/($receivedDelta+$lostDelta)}else{0}
          framesDecoded=$current.framesDecoded; decodeFps=if($previous){[math]::Max(0,[math]::Round(($current.framesDecoded-$previous.framesDecoded)/$elapsed))}else{0}
          framesDropped=$current.framesDropped; framesDroppedDelta=if($previous){[math]::Max(0,$current.framesDropped-$previous.framesDropped)}else{0}
          jitter=1000*$current.jitter
          jitterBufferMs=if($previous -and $emittedDelta -gt 0){1000*($current.jitterBufferDelay-$previous.jitterBufferDelay)/$emittedDelta}else{0}
          inboundPliPerMin=if($previous){[math]::Max(0,60*($current.pliCount-$previous.pliCount)/$elapsed)}else{0}
          inboundNackPerMin=if($previous){[math]::Max(0,60*($current.nackCount-$previous.nackCount)/$elapsed)}else{0}
          inboundFirPerMin=if($previous){[math]::Max(0,60*($current.firCount-$previous.firCount)/$elapsed)}else{0}
          freezeCount=$current.freezeCount; freezeDelta=if($previous){[math]::Max(0,$current.freezeCount-$previous.freezeCount)}else{0}
          width=$current.width; height=$current.height; codec=$current.codec; state='connected'; time=$current.time
        }
        $normalized | ConvertTo-Json -Depth 5 -Compress | Set-Content -LiteralPath $statsFile -Encoding UTF8
        $previous = $current
      } else {
        @{ detected=$false; source='webrtc-internals'; status='waiting-for-video'; time=[DateTimeOffset]::Now.ToUnixTimeMilliseconds() } | ConvertTo-Json -Compress | Set-Content -LiteralPath $statsFile -Encoding UTF8
      }
      $id++; Start-Sleep -Milliseconds 1000
    }
  } catch {
    Start-Sleep -Seconds 2
  }
}
