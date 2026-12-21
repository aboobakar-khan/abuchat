# abuchat is paused (21 Dec 2026)

Paused on 21 December 2026 at the owner's request. Nothing was deleted. The code, the install scripts, the provider keys, the VM, the Vercel project and its deployments all remain in place.

## What is off

- VM `ubuntu@130.210.13.49`, all stopped and disabled so they do not come back on reboot: `chat`, `chat-tunnel`, `chat-lhr`, `chat-url`, `chat-watchdog`, `chat-stage`.
- Vercel project `abuchat`: the domains `chat.theabubakar.com` and `abuchat.vercel.app` were detached from the project. The project and every deployment are untouched.
- With the services down the tunnels are gone too, so the `trycloudflare.com` and `lhr.life` URLs in older notes no longer resolve.

## What is still in place

- `/home/ubuntu/chat` on the VM: `server.py`, `client_template.py`, `chat.ps1`, `install.sh`, `install.ps1`, `config.json`, `b.sh`, `b.ps1`, the `*.key` provider keys, `chat.db`, and the systemd unit files. Staging copy in `/home/ubuntu/chat-stage`.
- Repo `github.com/aboobakar-khan/abuchat` with the client, the installer and `endpoint.txt`.
- Vercel project `prj_QtDyM5NZ5P5mpC1hGHMtSl7ZDl0m` with its production deployment.
- Vault entries for the provider keys and the VM SSH key.

## How to bring it back

1. Start the service and its helpers:

       ssh ubuntu@130.210.13.49 'sudo systemctl enable --now chat chat-tunnel chat-lhr chat-url chat-watchdog'

   Add `chat-stage` only if the staging copy is wanted.

2. Re-attach the two domains to the Vercel project. Dashboard: project `abuchat`, Settings, Domains, add `chat.theabubakar.com`, then `abuchat.vercel.app`. Or with the API:

       curl -X POST -H "Authorization: Bearer $VERCEL_TOKEN" -H "Content-Type: application/json" \
         -d '{"name":"chat.theabubakar.com"}' \
         https://api.vercel.com/v10/projects/prj_QtDyM5NZ5P5mpC1hGHMtSl7ZDl0m/domains

       curl -X POST -H "Authorization: Bearer $VERCEL_TOKEN" -H "Content-Type: application/json" \
         -d '{"name":"abuchat.vercel.app"}' \
         https://api.vercel.com/v10/projects/prj_QtDyM5NZ5P5mpC1hGHMtSl7ZDl0m/domains

3. Check and hand it back to the user:

       curl https://chat.theabubakar.com/health      # expect {"ok": true, ...}

   Windows: `irm https://chat.theabubakar.com/w | iex`
   Mac/Linux: `curl -sL https://chat.theabubakar.com/i | sh`

## Notes

- The stable domain is a Vercel proxy in front of the cloudflared quick tunnel. `chat-url.service` republishes the current tunnel URL, so no config edit is needed after a restart.
- Provider free-tier counters reset daily; `deepseek` had zero balance when this was paused.
