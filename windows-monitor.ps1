$ErrorActionPreference = "SilentlyContinue"
$port = 43781
$listener = [System.Net.Sockets.TcpListener]::new([System.Net.IPAddress]::Loopback, $port)
$listener.Start()
$script:lastEventCheck = [datetime]::MinValue
$script:gpuResetCount = 0
$script:lastGpuReset = $null
$script:yellowSince = $null
$script:redSince = $null
$script:yellowSent = $false
$script:redSent = $false
$script:notificationConfig = Join-Path $env:LOCALAPPDATA 'StreamPulse\notificaciones.json'
$script:notificationAudit = Join-Path $env:LOCALAPPDATA 'StreamPulse\notificaciones-audit.log'
$script:lastHealthLevel = $null
$script:lastHealthAt = $null
$script:greenCircle = [char]::ConvertFromUtf32(0x1F7E2)
$script:yellowCircle = [char]::ConvertFromUtf32(0x1F7E1)
$script:redCircle = [char]::ConvertFromUtf32(0x1F534)

function Write-NotificationAudit([string]$text) {
  "$(Get-Date -Format o) $text" | Add-Content -LiteralPath $script:notificationAudit -Encoding utf8
}

function Send-StreamPulseTelegram([string]$text) {
  if (-not (Test-Path -LiteralPath $script:notificationConfig)) { return [ordered]@{ ok=$false; error='Falta la configuracion local.' } }
  try {
    $config = Get-Content -Raw -LiteralPath $script:notificationConfig | ConvertFrom-Json
    if (-not $config.enabled -or -not $config.botToken -or -not $config.chatId) { return [ordered]@{ ok=$false; error='Telegram esta desactivado o incompleto.' } }
    $uri = "https://api.telegram.org/bot$($config.botToken)/sendMessage"
    $body = @{ chat_id = [string]$config.chatId; text = $text; disable_web_page_preview = $true } | ConvertTo-Json
    $result = Invoke-RestMethod -Uri $uri -Method Post -ContentType 'application/json; charset=utf-8' -Body ([Text.Encoding]::UTF8.GetBytes($body)) -TimeoutSec 12 -ErrorAction Stop
    Write-NotificationAudit "TELEGRAM_OK message_id=$($result.result.message_id) chat_id=$($result.result.chat.id)"
    return [ordered]@{ ok=$true; messageId=$result.result.message_id; chatId=[string]$result.result.chat.id }
  } catch {
    $log = Join-Path $env:LOCALAPPDATA 'StreamPulse\notificaciones-error.log'
    "$(Get-Date -Format o) $($_.Exception.Message)" | Add-Content -LiteralPath $log -Encoding utf8
    Write-NotificationAudit "TELEGRAM_ERROR $($_.Exception.Message)"
    return [ordered]@{ ok=$false; error=$_.Exception.Message }
  }
}

function Update-StreamPulseHealth($health) {
  $now = Get-Date
  $level = [string]$health.level
  if ($script:lastHealthAt -and ($now - $script:lastHealthAt).TotalSeconds -gt 5) {
    $script:yellowSince = $null; $script:redSince = $null
    $script:yellowSent = $false; $script:redSent = $false
    $script:lastHealthLevel = $null
  }
  $script:lastHealthAt = $now
  if ($health.streamStarted) {
    Write-NotificationAudit "TRIGGER stream_started"
    $null = Send-StreamPulseTelegram "$($script:greenCircle) STREAM PULSE - TRANSMISION INICIADA`nSe detecto el inicio de una transmision WebRTC.`nHora: $(Get-Date -Format 'HH:mm:ss')"
  }
  if ($level -ne $script:lastHealthLevel) {
    Write-NotificationAudit "HEALTH level=$level reasons=$($health.reasons)"
    $script:lastHealthLevel = $level
  }
  if ($level -eq 'yellow') {
    if (-not $script:yellowSince) { $script:yellowSince = $now; $script:yellowSent = $false }
    $script:redSince = $null; $script:redSent = $false
    if (-not $script:yellowSent -and ($now - $script:yellowSince).TotalSeconds -ge 60) {
      $script:yellowSent = $true
      Write-NotificationAudit "TRIGGER yellow elapsed=$([math]::Round(($now - $script:yellowSince).TotalSeconds,1))"
      $null = Send-StreamPulseTelegram "$($script:yellowCircle) STREAM PULSE - VIGILAR`nLa transmision lleva 1 minuto continuo en amarillo.`n`nMotivos: $($health.reasons)`nCalificacion: $($health.rating)"
    }
  } elseif ($level -eq 'red') {
    if (-not $script:redSince) { $script:redSince = $now; $script:redSent = $false }
    $script:yellowSince = $null; $script:yellowSent = $false
    if (-not $script:redSent -and ($now - $script:redSince).TotalSeconds -ge 2) {
      $script:redSent = $true
      Write-NotificationAudit "TRIGGER red elapsed=$([math]::Round(($now - $script:redSince).TotalSeconds,1))"
      $null = Send-StreamPulseTelegram "$($script:redCircle) STREAM PULSE - ALERTA CRITICA`nLa transmision lleva mas de 2 segundos continuos en rojo.`n`nMotivos: $($health.reasons)`nCalificacion: $($health.rating)"
    }
  } else {
    # Se restablecen los temporizadores, pero deliberadamente no se envía recuperación.
    $script:yellowSince = $null; $script:redSince = $null
    $script:yellowSent = $false; $script:redSent = $false
  }
}

function Get-StreamPulseStats {
  $net = Get-CimInstance Win32_PerfFormattedData_Tcpip_NetworkInterface |
    Where-Object { $_.Name -notmatch 'Loopback|isatap|Teredo' }
  $netIn = [double](($net | Measure-Object BytesReceivedPersec -Sum).Sum)
  $netOut = [double](($net | Measure-Object BytesSentPersec -Sum).Sum)

  $controllers = @(Get-CimInstance Win32_VideoController | Sort-Object Name | Select-Object -ExpandProperty Name)
  $engines = @(Get-CimInstance Win32_PerfFormattedData_GPUPerformanceCounters_GPUEngine |
    Where-Object { $_.Name -match 'engtype_(3D|Graphics|Compute)' })
  $encodeEngines = @(Get-CimInstance Win32_PerfFormattedData_GPUPerformanceCounters_GPUEngine |
    Where-Object { $_.Name -match 'engtype_(VideoEncode|Video_Encode)' })
  $gpuRows = @()
  for ($i = 0; $i -lt $controllers.Count; $i++) {
    $match = @($engines | Where-Object { $_.Name -match "phys_$i" })
    # El Administrador de tareas muestra el motor más ocupado de cada GPU.
    $usage = [double](($match | Measure-Object UtilizationPercentage -Maximum).Maximum)
    $encodeMatch = @($encodeEngines | Where-Object { $_.Name -match "phys_$i" })
    $encodeUsage = [double](($encodeMatch | Measure-Object UtilizationPercentage -Maximum).Maximum)
    if ($usage -gt 100) { $usage = 100 }
    $gpuRows += [ordered]@{ name = $controllers[$i]; usage = [math]::Round($usage, 1); videoEncode = [math]::Round($encodeUsage, 1) }
  }
  if (((Get-Date) - $script:lastEventCheck).TotalSeconds -ge 30) {
    $script:lastEventCheck = Get-Date
    $events = @(Get-WinEvent -FilterHashtable @{ LogName='System'; Id=4101; StartTime=(Get-Date).AddMinutes(-10) } -MaxEvents 20)
    $script:gpuResetCount = $events.Count
    $script:lastGpuReset = if ($events.Count) { $events[0].TimeCreated.ToString('o') } else { $null }
  }
  $rtcFile = Join-Path $env:LOCALAPPDATA 'StreamPulse\webrtc-internals-stats.json'
  $rtc = $null
  if (Test-Path -LiteralPath $rtcFile) {
    $rtc = Get-Content -Raw -LiteralPath $rtcFile | ConvertFrom-Json
    if ($rtc -and (([DateTimeOffset]::Now.ToUnixTimeMilliseconds() - [double]$rtc.time) -gt 5000)) { $rtc = $null }
  }
  [ordered]@{ netIn = $netIn; netOut = $netOut; gpus = $gpuRows; gpuResets10m = $script:gpuResetCount; lastGpuReset = $script:lastGpuReset; webrtcInternals = $rtc; time = [DateTimeOffset]::Now.ToUnixTimeMilliseconds() }
}

while ($true) {
  $client = $listener.AcceptTcpClient()
  try {
    $stream = $client.GetStream()
    $headerBuffer = [System.Collections.Generic.List[byte]]::new()
    $tail = 0
    while ($headerBuffer.Count -lt 65536) {
      $value = $stream.ReadByte()
      if ($value -lt 0) { break }
      $headerBuffer.Add([byte]$value)
      $tail = (($tail -shl 8) -bor $value) -band 0xffffffff
      if ($tail -eq 0x0d0a0d0a) { break }
    }
    $headerText = [System.Text.Encoding]::ASCII.GetString($headerBuffer.ToArray())
    $headerLines = $headerText -split "`r`n"
    $requestLine = $headerLines[0]
    $headers = @{}
    foreach ($line in $headerLines[1..($headerLines.Count-1)]) {
      if (-not $line) { continue }
      $parts = $line -split ':', 2
      if ($parts.Count -eq 2) { $headers[$parts[0].Trim().ToLowerInvariant()] = $parts[1].Trim() }
    }
    $method, $path = ($requestLine -split ' ')[0..1]
    Write-NotificationAudit "REQUEST method=$method path=$path"
    $requestData = $null
    if ($method -eq 'POST') {
      $length = if ($headers.ContainsKey('content-length')) { [int]$headers['content-length'] } else { 0 }
      $bodyBytes = New-Object byte[] $length
      $read = 0
      while ($read -lt $length) {
        $count = $stream.Read($bodyBytes, $read, $length-$read)
        if ($count -le 0) { break }
        $read += $count
      }
      if ($read -gt 0) { $requestData = [System.Text.Encoding]::UTF8.GetString($bodyBytes,0,$read) | ConvertFrom-Json }
    }
    if ($method -eq 'POST' -and $path -eq '/health') {
      if ($requestData) { Update-StreamPulseHealth $requestData }
      $json = '{"ok":true}'
    } elseif ($method -eq 'POST' -and $path -eq '/receiver-alert') {
      $circle = if ([string]$requestData.level -eq 'red') { $script:redCircle } else { $script:yellowCircle }
      $label = if ([string]$requestData.level -eq 'red') { 'ALERTA CRITICA' } else { 'VIGILAR' }
      Write-NotificationAudit "TRIGGER receiver level=$($requestData.level) score=$($requestData.score)"
      $alert = Send-StreamPulseTelegram "$circle STREAM PULSE - RECEPTOR - $label`nEl receptor mantuvo riesgo durante 10 segundos.`n`nRiesgo: $($requestData.score)/100`nMotivos: $($requestData.reasons)"
      $json = ($alert | ConvertTo-Json -Compress)
    } elseif ($method -eq 'GET' -and $path -eq '/config') {
      $config = if (Test-Path -LiteralPath $script:notificationConfig) { Get-Content -Raw -LiteralPath $script:notificationConfig | ConvertFrom-Json } else { $null }
      $configuredChat = if ($config -and $config.chatId) { [string]$config.chatId } else { '' }
      $json = ([ordered]@{ ok=$true; enabled=[bool]$config.enabled; hasToken=[bool]$config.botToken; chatId=$configuredChat } | ConvertTo-Json -Compress)
    } elseif ($method -eq 'POST' -and $path -eq '/config') {
      $current = if (Test-Path -LiteralPath $script:notificationConfig) { Get-Content -Raw -LiteralPath $script:notificationConfig | ConvertFrom-Json } else { $null }
      $token = if ($requestData.botToken) { [string]$requestData.botToken } elseif ($current.botToken) { [string]$current.botToken } else { '' }
      $saved = [ordered]@{ enabled=[bool]$requestData.enabled; botToken=$token.Trim(); chatId=([string]$requestData.chatId).Trim() }
      $saved | ConvertTo-Json | Set-Content -LiteralPath $script:notificationConfig -Encoding utf8
      Write-NotificationAudit "CONFIG enabled=$($saved.enabled) has_token=$([bool]$saved.botToken) chat_id=$($saved.chatId)"
      $json = ([ordered]@{ ok=$true; enabled=$saved.enabled; hasToken=[bool]$saved.botToken; chatId=$saved.chatId } | ConvertTo-Json -Compress)
    } elseif ($method -eq 'POST' -and $path -eq '/test') {
      $test = Send-StreamPulseTelegram "$($script:greenCircle) $($script:yellowCircle) $($script:redCircle) Stream Pulse: prueba enviada desde la configuracion de la extension."
      $json = ($test | ConvertTo-Json -Compress)
    } else {
      $json = (Get-StreamPulseStats | ConvertTo-Json -Depth 5 -Compress)
    }
    $body = [System.Text.Encoding]::UTF8.GetBytes($json)
    $header = "HTTP/1.1 200 OK`r`nContent-Type: application/json; charset=utf-8`r`nAccess-Control-Allow-Origin: *`r`nCache-Control: no-store`r`nContent-Length: $($body.Length)`r`nConnection: close`r`n`r`n"
    $headBytes = [System.Text.Encoding]::ASCII.GetBytes($header)
    $stream.Write($headBytes, 0, $headBytes.Length); $stream.Write($body, 0, $body.Length); $stream.Flush()
  } finally { $client.Close() }
}
