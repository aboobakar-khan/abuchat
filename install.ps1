# abuchat: find the live chat server and start the terminal client.
$ErrorActionPreference = "Continue"
$clientSha256 = "f9012ae64040bc677889e7c6b99486588845524f0d3f97cd772a9f8005e540f9"
$clientSha256 = "f9012ae64040bc677889e7c6b99486588845524f0d3f97cd772a9f8005e540f9"
$ptrs = @("https://ntfy.sh/abuchat-7823b6dbb220/json?poll=1", "https://ntfy.envs.net/abuchat-7823b6dbb220/json?poll=1")
$payload = ""
foreach ($p in $ptrs) {
  try {
    $body = (Invoke-WebRequest -UseBasicParsing -TimeoutSec 12 $p).Content
    $m = [regex]::Matches($body, '"message":"([^"]*)"')
    if ($m.Count -gt 0) { $payload = $m[$m.Count - 1].Groups[1].Value; break }
  } catch { }
}
if (-not $payload) { Write-Host "chat: could not reach the directory of servers, try again in a minute"; return }
$base = ""
foreach ($e in ($payload -split ",")) {
  try { $null = Invoke-WebRequest -UseBasicParsing -TimeoutSec 6 ("$e/health"); $base = $e; break } catch { }
}
if (-not $base) { Write-Host "chat: the server is not reachable right now, try again in a minute"; return }
$tmp = Join-Path $env:TEMP "abuchat_client.py"
try { Invoke-WebRequest -UseBasicParsing -TimeoutSec 25 "$base/c.py" -OutFile $tmp } catch { Write-Host "chat: could not download the client"; return }
$got = (Get-FileHash -Algorithm SHA256 -Path $tmp).Hash.ToLower()
if ($got -ne $clientSha256) {
  Remove-Item -Force $tmp -ErrorAction SilentlyContinue
  Write-Host "chat: the client this server offered does not match its published checksum."
  Write-Host "chat: refusing to run it. nothing was sent. try again later."
  return
}
$got = (Get-FileHash -Algorithm SHA256 -Path $tmp).Hash.ToLower()
if ($got -ne $clientSha256) {
  Remove-Item -Force $tmp -ErrorAction SilentlyContinue
  Write-Host "chat: the client this server offered does not match its published checksum."
  Write-Host "chat: refusing to run it. nothing was sent. try again later."
  return
}
$py = $null
if (Get-Command python -ErrorAction SilentlyContinue) { $py = "python" }
elseif (Get-Command py -ErrorAction SilentlyContinue) { $py = "py" }
if (-not $py) { Write-Host "chat needs python installed. install it, then run this again."; return }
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
