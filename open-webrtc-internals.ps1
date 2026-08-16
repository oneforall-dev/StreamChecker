$ErrorActionPreference = 'SilentlyContinue'
$url = [uri]::EscapeDataString('chrome://webrtc-internals/?statsInterval=500')
for ($attempt = 0; $attempt -lt 30; $attempt++) {
  try {
    $targets = Invoke-RestMethod 'http://127.0.0.1:9222/json/list' -TimeoutSec 2
    if ($targets | Where-Object { $_.url -match '^(brave|chrome)://webrtc-internals' }) { exit 0 }
    $null = Invoke-RestMethod -Method Put "http://127.0.0.1:9222/json/new?$url" -TimeoutSec 3
    exit 0
  } catch {
    Start-Sleep -Milliseconds 500
  }
}
exit 1
