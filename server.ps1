# Chart Analyst - local server
# Serves index.html and fetches prices from Twelve Data using YOUR api key.
# The key stays on this PC: the browser only ever talks to http://localhost.
#
# Run:  powershell -ExecutionPolicy Bypass -File .\server.ps1
# Stop: Ctrl+C

param([int]$Port = 8787)

$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

$root    = if ($PSScriptRoot) { $PSScriptRoot } else { (Get-Location).Path }
$keyFile = Join-Path $root 'apikey.txt'
$page    = Join-Path $root 'index.html'
if (-not (Test-Path $page)) { throw "index.html not found next to server.ps1 ($root)." }

# ---- API key: environment variable, then apikey.txt, then ask ----
$key = $env:TWELVEDATA_KEY
if (-not $key -and (Test-Path $keyFile)) { $key = (Get-Content $keyFile -Raw).Trim() }
if (-not $key) {
    Write-Host ''
    Write-Host 'No Twelve Data API key found. Get a free one at https://twelvedata.com/account/api-keys'
    $sec = Read-Host 'Paste your API key' -AsSecureString
    $key = [Runtime.InteropServices.Marshal]::PtrToStringAuto([Runtime.InteropServices.Marshal]::SecureStringToBSTR($sec))
    if (-not $key) { throw 'No key entered.' }
    $save = Read-Host 'Save it to apikey.txt next to this script so you are not asked again? (y/n)'
    if ($save -match '^[yY]') { Set-Content -Path $keyFile -Value $key -NoNewline; Write-Host 'Saved to apikey.txt (keep that file private).' }
}
$key = $key.Trim()

$intervals = @('1min','5min','15min','1h','4h','1day','1week','1month')

function Send-Bytes($ctx, [int]$code, [string]$type, [byte[]]$bytes) {
    $r = $ctx.Response
    $r.StatusCode = $code
    $r.ContentType = $type
    $r.Headers['Cache-Control'] = 'no-store'
    $r.ContentLength64 = $bytes.Length
    $r.OutputStream.Write($bytes, 0, $bytes.Length)
    $r.OutputStream.Close()
}
function Send-Json($ctx, [int]$code, $obj) {
    $json = $obj | ConvertTo-Json -Compress
    Send-Bytes $ctx $code 'application/json; charset=utf-8' ([Text.Encoding]::UTF8.GetBytes($json))
}

$listener = New-Object Net.HttpListener
$listener.Prefixes.Add("http://localhost:$Port/")
try { $listener.Start() }
catch {
    Write-Host "Could not start on port $Port. Another program may be using it. Try: .\server.ps1 -Port 8788" -ForegroundColor Red
    throw
}

Write-Host ''
Write-Host "Chart Analyst is running at http://localhost:$Port/  (Ctrl+C to stop)" -ForegroundColor Green
Start-Process "http://localhost:$Port/"

try {
    while ($listener.IsListening) {
        # Async wait so Ctrl+C still works while idle.
        $ar = $listener.BeginGetContext($null, $null)
        while (-not $ar.AsyncWaitHandle.WaitOne(300)) { }
        $ctx = $listener.EndGetContext($ar)
        try {
            $path = $ctx.Request.Url.AbsolutePath
            if ($path -eq '/' -or $path -eq '/index.html') {
                Send-Bytes $ctx 200 'text/html; charset=utf-8' ([IO.File]::ReadAllBytes($page))
            }
            elseif ($path -eq '/api/ts') {
                $q   = $ctx.Request.QueryString
                $sym = [string]$q['symbol']
                $iv  = [string]$q['interval']
                $n   = 100
                [void][int]::TryParse([string]$q['n'], [ref]$n)
                $n = [Math]::Max(30, [Math]::Min(200, $n))
                if ($sym -notmatch '^[A-Za-z0-9./:\-]{1,20}$') { Send-Json $ctx 400 @{ status = 'error'; message = 'Invalid symbol.' }; continue }
                if ($intervals -notcontains $iv)               { Send-Json $ctx 400 @{ status = 'error'; message = 'Invalid timeframe.' }; continue }
                $symEnc = [uri]::EscapeDataString($sym)
                $url = "https://api.twelvedata.com/time_series?symbol=$symEnc&interval=$iv&outputsize=$n&format=JSON&apikey=$key"
                try {
                    $resp = Invoke-WebRequest -Uri $url -UseBasicParsing -TimeoutSec 20
                    Send-Bytes $ctx 200 'application/json; charset=utf-8' ([Text.Encoding]::UTF8.GetBytes($resp.Content))
                    Write-Host ("{0}  {1} {2} x{3}  ok" -f (Get-Date -Format 'HH:mm:ss'), $sym, $iv, $n)
                }
                catch {
                    $msg = ([string]$_.Exception.Message).Replace($key, '***')
                    Write-Host ("{0}  {1} {2}  FAILED: {3}" -f (Get-Date -Format 'HH:mm:ss'), $sym, $iv, $msg) -ForegroundColor Yellow
                    Send-Json $ctx 502 @{ status = 'error'; message = "Could not reach Twelve Data: $msg" }
                }
            }
            else {
                Send-Bytes $ctx 404 'text/plain; charset=utf-8' ([Text.Encoding]::UTF8.GetBytes('Not found'))
            }
        }
        catch {
            try { Send-Json $ctx 500 @{ status = 'error'; message = 'Server error.' } } catch { }
        }
    }
}
finally {
    $listener.Stop()
    $listener.Close()
}
