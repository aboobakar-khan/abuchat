# abu coding chat - Windows client.
# Needs only Windows PowerShell 5.1: no python, no admin, no modules.
# Safe to run as a pasted one-liner (irm ... | iex); it never writes a .ps1 to disk.
$ErrorActionPreference = 'Continue'
try { [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12 } catch { }

$Hosts = @(
  'https://github.com/aboobakar-khan/abuchat/raw/main/endpoint.txt',
  'https://raw.githubusercontent.com/aboobakar-khan/abuchat/main/endpoint.txt',
  'https://cdn.jsdelivr.net/gh/aboobakar-khan/abuchat@main/endpoint.txt',
  'https://raw.githack.com/aboobakar-khan/abuchat/main/endpoint.txt',
  'https://cdn.statically.io/gh/aboobakar-khan/abuchat/main/endpoint.txt'
)
$Baked = 'https://pathology-office-hewlett-happy.trycloudflare.com'
$Tmp = $env:TEMP
if (-not $Tmp) { $Tmp = $env:USERPROFILE }
if (-not $Tmp) { try { $Tmp = [IO.Path]::GetTempPath() } catch { } }
if (-not $Tmp) { $Tmp = '.' }
$SessFile = Join-Path $Tmp '.abuchat_session_ps'
$ModelFile = Join-Path $Tmp '.abuchat_model_ps'
$StyleFile = Join-Path $Tmp '.abuchat_style_ps'
$script:Base = ''
$script:Token = ''
$script:Used = ''

function Get-Text([string]$Url) {
  return (Invoke-RestMethod -Uri $Url -UseBasicParsing -TimeoutSec 15)
}

function Resolve-Endpoints {
  $out = New-Object System.Collections.ArrayList
  foreach ($h in $Hosts) {
    try {
      $t = Get-Text $h
      foreach ($line in ($t -split "`n")) {
        $u = $line.Trim().TrimEnd('/')
        if ($u -match '^https?://' -and -not $out.Contains($u)) { [void]$out.Add($u) }
      }
    } catch { }
  }
  if (-not $out.Contains($Baked)) { [void]$out.Add($Baked) }
  return $out
}

function Test-Live([string]$Base) {
  try {
    $h = Get-Text ($Base + '/health')
    return [bool]$h.ok
  } catch { return $false }
}

function Get-Token([string]$Base) {
  try { return (Get-Text ($Base + '/token')).token } catch { return '' }
}

function Get-Providers {
  try { return (Get-Text ($script:Base + '/health')).providers } catch { return @() }
}

function Load-Session {
  if (Test-Path $SessFile) {
    $s = (Get-Content $SessFile -Raw).Trim()
    if ($s) { return $s }
  }
  $s = ([guid]::NewGuid().ToString('N')).Substring(0, 16)
  try { Set-Content -Path $SessFile -Value $s -NoNewline -Encoding ASCII } catch { }
  return $s
}

function Get-Style {
  if (Test-Path $StyleFile) {
    $s = (Get-Content $StyleFile -Raw).Trim()
    if ($s -eq 'general' -or $s -eq 'lab') { return $s }
  }
  return 'general'
}

function Style-Chosen {
  if (Test-Path $StyleFile) {
    $s = (Get-Content $StyleFile -Raw).Trim()
    return ($s -eq 'general' -or $s -eq 'lab')
  }
  return $false
}

function Set-Style([string]$Name) { try { Set-Content -Path $StyleFile -Value $Name -NoNewline -Encoding ASCII } catch { } }

function Get-Pinned {
  if (Test-Path $ModelFile) { return (Get-Content $ModelFile -Raw).Trim() }
  return ''
}

function Set-Pinned([string]$Name) { try { Set-Content -Path $ModelFile -Value $Name -NoNewline -Encoding ASCII } catch { } }

function Get-ProjectFiles {
  $exts = @('.c', '.cpp', '.cc', '.h', '.py', '.java', '.txt', '.md', '.cs')
  try {
    return @(Get-ChildItem -Path (Get-Location) -File -ErrorAction SilentlyContinue |
      Where-Object { $exts -contains $_.Extension.ToLower() -and $_.Length -lt 200000 } |
      Sort-Object Length | Select-Object -First 6)
  } catch { return @() }
}

function Get-Context($Files) {
  $ctx = New-Object System.Collections.ArrayList
  $total = 0
  foreach ($f in $Files) {
    try { $body = Get-Content -Path $f.FullName -Raw -ErrorAction Stop } catch { continue }
    if ($null -eq $body) { $body = '' }
    if ($body.Length -gt 12000) { $body = $body.Substring(0, 12000) }
    if ($total + $body.Length -gt 30000) { break }
    $total += $body.Length
    [void]$ctx.Add(@{ path = $f.Name; content = $body })
  }
  return , $ctx
}

function Send-Chat([string]$Question, $Ctx) {
  $payload = @{
    session  = $script:Session
    message  = $Question
    context  = @($Ctx)
    manifest = @($Ctx | ForEach-Object { $_.path })
    git      = ''
    provider = (Get-Pinned)
    pin      = [bool](Get-Pinned)
    style    = (Get-Style)
    style_explicit = (Style-Chosen)
  } | ConvertTo-Json -Depth 6 -Compress

  $req = [System.Net.HttpWebRequest]::Create($script:Base + '/api/chat')
  $req.Method = 'POST'
  $req.ContentType = 'application/json'
  $req.Accept = 'application/x-ndjson'
  $req.Timeout = 180000
  $req.ReadWriteTimeout = 180000
  $req.Headers.Add('X-Token', $script:Token)
  try {
    $req.Proxy = [System.Net.WebRequest]::DefaultWebProxy
    if ($req.Proxy) { $req.Proxy.Credentials = [System.Net.CredentialCache]::DefaultCredentials }
  } catch { }
  $bytes = [Text.Encoding]::UTF8.GetBytes($payload)
  $req.ContentLength = $bytes.Length
  try {
    $st = $req.GetRequestStream()
    $st.Write($bytes, 0, $bytes.Length)
    $st.Close()
    $resp = $req.GetResponse()
  } catch {
    $r = $_.Exception.Response
    if ($r) {
      try {
        $sr = New-Object IO.StreamReader($r.GetResponseStream())
        $body = $sr.ReadToEnd()
        $j = $body | ConvertFrom-Json
        Write-Host ('[' + $j.error + ']')
      } catch { Write-Host '[the server refused that request]' }
    } else {
      Write-Host ('[connection failed: ' + $_.Exception.Message + ']')
      Write-Host '[check the internet or the proxy, then run the same command again]'
    }
    return
  }

  $sr = New-Object IO.StreamReader($resp.GetResponseStream())
  $buf = ''
  $script:Used = ''
  while ($true) {
    $line = $sr.ReadLine()
    if ($null -eq $line) { break }
    $line = $line.Trim()
    if (-not $line) { continue }
    try { $ev = $line | ConvertFrom-Json } catch { continue }
    if ($ev.t -eq 'p') { $script:Used = $ev.v }
    elseif ($ev.t -eq 'd') {
      $buf += $ev.v
      while ($buf.Contains("`n")) {
        $i = $buf.IndexOf("`n")
        $out = $buf.Substring(0, $i)
        $buf = $buf.Substring($i + 1)
        if ($out -notmatch '^\s*```') { Write-Host $out }
      }
    }
    elseif ($ev.t -eq 'e') { Write-Host ('[' + $ev.v + ']') }
    elseif ($ev.t -eq 'cut') { Write-Host ('[' + $ev.v + ']') }
  }
  if ($buf -and $buf -notmatch '^\s*```') { Write-Host $buf -NoNewline }
  Write-Host ''
  if ($script:Used) { Write-Host ('[' + $script:Used + ']') }
}

function Show-Help {
  Write-Host '/model: pick the model'
  Write-Host '/style: lab format or plain coding help'
  Write-Host '/files: list project files'
  Write-Host '/reset: forget the conversation'
  Write-Host '/quit: leave'
  Write-Host '/help: this list'
}

# --- start ---
$eps = Resolve-Endpoints
foreach ($e in $eps) {
  if (Test-Live $e) { $script:Base = $e; break }
}
if (-not $script:Base) {
  Write-Host 'chat: no live server right now. run the same command again in a minute.'
  return
}
$script:Token = Get-Token $script:Base
if (-not $script:Token) {
  Write-Host 'chat: reached the server but could not get access. try again in a minute.'
  return
}
$script:Session = Load-Session
$files = Get-ProjectFiles
$ctx = Get-Context $files
$head = 'abu coding chat (project: ' + (Get-Location).Path
if ($ctx.Count -eq 0) { $head += ' - no files sent' }
$head += ')'
$pinned = Get-Pinned
if ($pinned) { $head += ' - model: ' + $pinned }
Write-Host $head
Write-Host ''
Show-Help
Write-Host ''

while ($true) {
  Write-Host -NoNewline '> '
  $line = Read-Host
  if ($null -eq $line) { break }
  $line = $line.Trim()
  if (-not $line) { continue }
  $low = $line.ToLower()
  if ($low -eq '/quit' -or $low -eq '/exit') { break }
  elseif ($low -eq '/help' -or $low -eq '/?') { Show-Help; continue }
  elseif ($low -eq '/files') {
    if ($ctx.Count -eq 0) { Write-Host 'no project files found in this folder' }
    else { foreach ($c in $ctx) { Write-Host ('  ' + $c.path + '  (' + $c.content.Length + ' chars)') } }
    continue
  }
  elseif ($low -eq '/reset') {
    try {
      $b = @{ session = $script:Session } | ConvertTo-Json -Compress
      Invoke-RestMethod -Uri ($script:Base + '/api/reset') -Method Post -Body $b -ContentType 'application/json' -UseBasicParsing -TimeoutSec 20 | Out-Null
      Write-Host 'conversation cleared'
    } catch { Write-Host '[could not clear the conversation]' }
    continue
  }
  elseif ($low -eq '/style' -or $low.StartsWith('/style ')) {
    $want = $low.Substring(6).Trim()
    if (-not $want) { Write-Host ('style: ' + (Get-Style)); continue }
    if ($want -eq 'lab' -or $want -eq 'general') { Set-Style $want; Write-Host ('style: ' + $want) }
    else { Write-Host 'use lab or general' }
    continue
  }
  elseif ($low -eq '/model' -or $low.StartsWith('/model ')) {
    $provs = Get-Providers
    $want = $low.Substring(6).Trim()
    if (-not $want) {
      $cur = Get-Pinned
      if ($cur) { Write-Host ('pinned to ' + $cur) } else { Write-Host 'auto (failover order)' }
      foreach ($p in $provs) { Write-Host ('  ' + $p.id + '  ' + $p.model) }
      Write-Host 'use /model <name> to pin one, /model auto to go back'
      continue
    }
    if ($want -eq 'auto') { Set-Pinned ''; Write-Host 'back to auto (failover order)'; continue }
    $hit = @($provs | Where-Object { $_.id -eq $want })
    if ($hit.Count -eq 0) {
      Write-Host ('no such model: ' + $want + '. slots: ' + (($provs | ForEach-Object { $_.id }) -join ', '))
      continue
    }
    Set-Pinned $want
    Write-Host ('pinned to ' + $want + ' for this machine; /model auto to undo')
    continue
  }

  Send-Chat $line $ctx
}
