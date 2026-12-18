# abuchat: find the live chat server and start the terminal client.
# Works on Windows PowerShell 5.1 (the one that ships with Windows) and on 7+.
$ErrorActionPreference = "Continue"
try {
  [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
} catch { }

$clientSha256 = "1c292c297bec8e81f16da917a6a1cb746be0835a0f5e39de5457d6584fab5e20"
$stamp = [DateTime]::UtcNow.Ticks
$shaSource = "https://raw.githubusercontent.com/aboobakar-khan/abuchat/main/client.sha256?t=$stamp"
# Last resort if every pointer is unreachable. May be stale; the pointers are refreshed.
$baked = "https://pathology-office-hewlett-happy.trycloudflare.com,https://413c9f66bfdf703f-130-210-13-49.serveousercontent.com"
$sources = @(
  @{ name = "github"; url = "https://raw.githubusercontent.com/aboobakar-khan/abuchat/main/endpoint.txt?t=$stamp"; kind = "plain" },
  @{ name = "ntfy.sh"; url = "https://ntfy.sh/abuchat-7823b6dbb220/json?poll=1"; kind = "ntfy" },
  @{ name = "ntfy.envs.net"; url = "https://ntfy.envs.net/abuchat-7823b6dbb220/json?poll=1"; kind = "ntfy" }
)

function Get-Text($uri, $seconds) {
  try {
    $r = Invoke-WebRequest -UseBasicParsing -TimeoutSec $seconds -Uri $uri
    return $r.Content
  } catch {
    Write-Host ("  {0} failed: {1}" -f $uri, $_.Exception.Message)
    return $null
  }
}

$endpoints = @()
foreach ($s in $sources) {
  Write-Host ("looking up {0} ..." -f $s.name)
  $body = Get-Text $s.url 8
  if (-not $body) { continue }
  if ($s.kind -eq "plain") {
    foreach ($line in ($body -split "`n")) {
      $l = $line.Trim()
      if ($l.StartsWith("http")) { $endpoints += $l }
    }
    if ($endpoints.Count -eq 0) { Write-Host ("  {0} replied but listed no server" -f $s.name) }
  } else {
    $m = [regex]::Matches($body, '"message":"([^"]*)"')
    if ($m.Count -gt 0) {
      $payload = $m[$m.Count - 1].Groups[1].Value
      foreach ($e in ($payload -split ",")) {
        $t = $e.Trim()
        if ($t.StartsWith("http")) { $endpoints += $t }
      }
    } else {
      Write-Host ("  {0} replied but had no entry in it" -f $s.name)
    }
  }
  if ($endpoints.Count -gt 0) { break }
}

if ($endpoints.Count -eq 0) {
  Write-Host "every pointer is unreachable, trying the built-in server address"
  foreach ($e in ($baked -split ",")) {
    $t = $e.Trim()
    if ($t.StartsWith("http")) { $endpoints += $t }
  }
}

$base = ""
foreach ($e in $endpoints) {
  Write-Host ("checking {0} ..." -f $e)
  try {
    $null = Invoke-WebRequest -UseBasicParsing -TimeoutSec 8 -Uri ("{0}/health" -f $e)
    $base = $e
    break
  } catch {
    Write-Host ("  no answer: {0}" -f $_.Exception.Message)
  }
}
if (-not $base) {
  Write-Host "chat: no server answered. try again in a minute; if it keeps failing, tell abu."
  return
}

$tmp = Join-Path $env:TEMP "abuchat_client.py"
try {
  Invoke-WebRequest -UseBasicParsing -TimeoutSec 25 -Uri ("{0}/c.py" -f $base) -OutFile $tmp
} catch {
  Write-Host ("chat: could not download the client: {0}" -f $_.Exception.Message)
  return
}
$got = (Get-FileHash -Algorithm SHA256 -Path $tmp).Hash.ToLower()
$allowed = @($clientSha256)
try {
  $shaBody = (Invoke-WebRequest -UseBasicParsing -TimeoutSec 8 -Uri $shaSource).Content
  foreach ($line in ($shaBody -split "`n")) { $h = $line.Trim().ToLower(); if ($h.Length -eq 64) { $allowed += $h } }
} catch { Write-Host "  (could not fetch the checksum list, using the built-in one)" }
if ($allowed -notcontains $got) {
  Remove-Item -Force $tmp -ErrorAction SilentlyContinue
  Write-Host "chat: the client this server offered does not match its published checksum."
  Write-Host "chat: refusing to run it. nothing was sent."
  return
}

$py = $null
if (Get-Command python -ErrorAction SilentlyContinue) { $py = "python" }
elseif (Get-Command py -ErrorAction SilentlyContinue) { $py = "py" }
elseif (Get-Command python3 -ErrorAction SilentlyContinue) { $py = "python3" }
if (-not $py) {
  Write-Host "chat needs Python. install it from python.org (tick 'Add python to PATH'), then run this again."
  return
}
& $py $tmp

# Offer the "abu" shortcut once, never silently.
$marker = Join-Path $env:USERPROFILE ".abuchat_shortcut_asked"
if (-not (Test-Path $marker) -and -not (Get-Command abu -ErrorAction SilentlyContinue)) {
  $ans = Read-Host "Want a shortcut so next time you only type: abu ? [y/N]"
  if ($ans -match "^(y|Y|yes|YES)$") {
    $dir = Join-Path $env:LOCALAPPDATA "Microsoft\WindowsApps"
    if (-not (Test-Path $dir)) {
      $dir = Join-Path $env:USERPROFILE "bin"
      New-Item -ItemType Directory -Force -Path $dir | Out-Null
      $old = [Environment]::GetEnvironmentVariable("PATH", "User")
      if ($old -notlike "*$dir*") {
        [Environment]::SetEnvironmentVariable("PATH", "$old;$dir", "User")
        $env:PATH = "$env:PATH;$dir"
        Write-Host "added $dir to your user PATH (new terminals will see it)"
      }
    }
    $cmd = Join-Path $dir "abu.cmd"
    Set-Content -Path $cmd -Value "@echo off" -Encoding ASCII
    Add-Content -Path $cmd -Value 'powershell -NoProfile -Command "irm https://is.gd/abuchatw | iex"' -Encoding ASCII
    Write-Host "installed $cmd - open a new terminal and type: abu"
  } else {
    Write-Host "ok, no shortcut."
  }
  New-Item -ItemType File -Force -Path $marker | Out-Null
}
