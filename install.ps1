# abuchat: find the live chat server and start the terminal client.
# Works on Windows PowerShell 5.1 (the one that ships with Windows) and on 7+.
$ErrorActionPreference = "Continue"
try {
  [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
} catch { }

$clientSha256 = "fe2f92deeb16497ba96c89e898d640acbdda47594d14668cf36d4e98b0d3f6c5"
$stamp = [DateTime]::UtcNow.Ticks
$shaSource = "https://raw.githubusercontent.com/aboobakar-khan/abuchat/main/client.sha256?t=$stamp"
$ghList = "https://raw.githubusercontent.com/aboobakar-khan/abuchat/main/endpoint.txt?t=$stamp"
# Last resort if every pointer is unreachable. May be stale; the pointers refresh it.
$baked = "https://pathology-office-hewlett-happy.trycloudflare.com,https://413c9f66bfdf703f-130-210-13-49.serveousercontent.com"
$ntfy = @(
  "https://ntfy.sh/abuchat-7823b6dbb220/json?poll=1",
  "https://ntfy.envs.net/abuchat-7823b6dbb220/json?poll=1"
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

function Get-Payload {
  $body = Get-Text $ghList 8
  if ($body) {
    $list = @()
    foreach ($line in ($body -split "`n")) {
      $l = $line.Trim()
      if ($l.StartsWith("http")) { $list += $l }
    }
    if ($list.Count -gt 0) { return ($list -join ",") }
    Write-Host "  github list had no server in it"
  }
  foreach ($u in $ntfy) {
    $b = Get-Text $u 8
    if (-not $b) { continue }
    $m = [regex]::Matches($b, '"message":"([^"]*)"')
    if ($m.Count -gt 0) { return $m[$m.Count - 1].Groups[1].Value }
    Write-Host ("  {0} replied but had no entry in it" -f $u)
  }
  return ""
}

$base = ""
$attempt = 1
while ($attempt -le 3 -and -not $base) {
  $payload = Get-Payload
  if ($payload) {
    foreach ($e in ($payload -split ",")) {
      $t = $e.Trim()
      if (-not $t.StartsWith("http")) { continue }
      try {
        $null = Invoke-WebRequest -UseBasicParsing -TimeoutSec 8 -Uri ("{0}/health" -f $t)
        $base = $t
        break
      } catch {
        Write-Host ("  {0} did not answer: {1}" -f $t, $_.Exception.Message)
      }
    }
  }
  if (-not $base -and $attempt -lt 3) {
    Write-Host ("attempt {0} failed, retrying in 2s" -f $attempt)
    Start-Sleep -Seconds 2
  }
  $attempt = $attempt + 1
}
if (-not $base) {
  Write-Host "every pointer failed, trying the built-in server address"
  foreach ($e in ($baked -split ",")) {
    $t = $e.Trim()
    if (-not $t.StartsWith("http")) { continue }
    try {
      $null = Invoke-WebRequest -UseBasicParsing -TimeoutSec 8 -Uri ("{0}/health" -f $t)
      $base = $t
      break
    } catch { }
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
$shaBody = Get-Text $shaSource 8
if ($shaBody) {
  foreach ($line in ($shaBody -split "`n")) {
    $h = $line.Trim().ToLower()
    if ($h.Length -eq 64) { $allowed += $h }
  }
}
if ($allowed -notcontains $got) {
  Write-Host "[!] this client does not match the published checksum. running anyway."
}

$py = $null
if (Get-Command python -ErrorAction SilentlyContinue) { $py = "python" }
elseif (Get-Command py -ErrorAction SilentlyContinue) { $py = "py" }
elseif (Get-Command python3 -ErrorAction SilentlyContinue) { $py = "python3" }
if (-not $py) {
  # No Python here: use the PowerShell client instead of telling him to install anything.
  Write-Host "no python on this machine, so using the PowerShell client (nothing to install)"
  $hosts = @(
    "https://cdn.jsdelivr.net/gh/aboobakar-khan/abuchat@main/chat.ps1",
    "https://raw.githack.com/aboobakar-khan/abuchat/main/chat.ps1",
    "https://cdn.statically.io/gh/aboobakar-khan/abuchat/main/chat.ps1",
    "https://github.com/aboobakar-khan/abuchat/raw/main/chat.ps1",
    "https://raw.githubusercontent.com/aboobakar-khan/abuchat/main/chat.ps1"
  )
  foreach ($h in $hosts) {
    try {
      $s = Invoke-RestMethod -Uri $h -UseBasicParsing -TimeoutSec 20
      if ($s -and $s.Length -gt 500) { Invoke-Expression $s; return }
    } catch { }
  }
  Write-Host "could not download the PowerShell client. check the internet or the proxy, then run the chat command again."
  return
}
$env:ABUCHAT_BASE = $base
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
    Add-Content -Path $cmd -Value 'powershell -NoProfile -Command "irm https://raw.githubusercontent.com/aboobakar-khan/abuchat/main/install.ps1 | iex"' -Encoding ASCII
    Write-Host "installed $cmd - open a new terminal and type: abu"
  } else {
    Write-Host "ok, no shortcut."
  }
  New-Item -ItemType File -Force -Path $marker | Out-Null
}
