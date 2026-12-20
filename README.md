# abuchat

Terminal coding chat. One command, and it finds the live server by itself.

    macOS/Linux/WSL/Git Bash:  curl -sL is.gd/abuchat | sh
    Windows PowerShell:        irm is.gd/abuchatw | iex

## Stable address

    https://chat.theabubakar.com

That name never changes. It is a Vercel project (`abuchat`, function `api/proxy.js`)
that answers every path by forwarding to whichever tunnel is alive right now:

    /health      server and provider health
    /token       access token the client uses
    /providers   provider list
    /c.py        the terminal client
    /api/chat    the streaming chat endpoint

`/_proxy` shows which tunnel the proxy is currently using.

The proxy reads `endpoint.txt` (this repo), then the ntfy pointer topics, then a
built-in address, and forwards to the first one whose `/health` answers. It caches
that choice for 45 seconds. So a tunnel restart costs a few seconds, and the
address you paste never changes.

## Files

    endpoint.txt        live addresses, stable name first (rewritten automatically)
    install.sh          macOS/Linux installer
    install.ps1         Windows installer
    chat.ps1            Windows client
    client.sha256       accepted checksums for the client served at /c.py

## What keeps it alive

On the VM (130.210.13.49, systemd):

    chat.service          the chat server on 127.0.0.1:8791
    chat-tunnel.service   cloudflared quick tunnel
    chat-lhr.service      localhost.run tunnel (second, independent)
    chat-url.service      publishes the live list to ntfy and to endpoint.txt
    chat-watchdog.service restarts a broken piece, and opens one issue here
                          ("abuchat: no live endpoint") while nothing answers

So a tunnel restart rewrites `endpoint.txt` within about 30 seconds, and if both
tunnels are down the watchdog says so in this repo's issues instead of failing
silently. No tokens are stored in this repo; the publisher reads its token from
`~/chat/.github_token` on the VM.
