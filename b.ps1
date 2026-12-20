# abu chat launcher: tries several download hosts and runs the first that answers.
try { [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12 } catch { }
$u = @(
  'https://chat.theabubakar.com/chat.ps1',
  'https://cdn.jsdelivr.net/gh/aboobakar-khan/abuchat@main/chat.ps1',
  'https://raw.githack.com/aboobakar-khan/abuchat/main/chat.ps1',
  'https://cdn.statically.io/gh/aboobakar-khan/abuchat/main/chat.ps1',
  'https://github.com/aboobakar-khan/abuchat/raw/main/chat.ps1',
  'https://raw.githubusercontent.com/aboobakar-khan/abuchat/main/chat.ps1'
)
foreach ($h in $u) {
  try {
    $s = Invoke-RestMethod -Uri $h -UseBasicParsing -TimeoutSec 20
    if ($s -and $s.Length -gt 500) { Write-Host ("abu: using " + $h); Invoke-Expression $s; return }
  } catch { }
}
Write-Host 'abu: none of the download hosts answered. check the internet or the proxy, then run the same command again.'
