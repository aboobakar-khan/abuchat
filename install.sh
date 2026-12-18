#!/bin/sh
# abuchat: find the live chat server and start the terminal client.
# Safe to paste from a pipe: it reopens the terminal for the chat itself.
set -u
CLIENT_SHA256="f9012ae64040bc677889e7c6b99486588845524f0d3f97cd772a9f8005e540f9"
CLIENT_SHA256="f9012ae64040bc677889e7c6b99486588845524f0d3f97cd772a9f8005e540f9"
P1="https://ntfy.sh/abuchat-7823b6dbb220/json?poll=1"
P2="https://ntfy.envs.net/abuchat-7823b6dbb220/json?poll=1"
payload=""
for p in "$P1" "$P2"; do
  body=$(curl -fsS -m 12 "$p" 2>/dev/null) || continue
  line=$(printf '%s' "$body" | grep -o '"message":"[^"]*"' | tail -1 | sed 's/^"message":"//; s/"$//')
  if [ -n "$line" ]; then payload="$line"; break; fi
done
if [ -z "$payload" ]; then
  echo "chat: could not reach the directory of servers, try again in a minute"
  exit 1
fi
base=""
for e in $(printf '%s' "$payload" | tr ',' ' '); do
  if curl -fsS -m 6 "$e/health" >/dev/null 2>&1; then base="$e"; break; fi
done
if [ -z "$base" ]; then
  echo "chat: the server is not reachable right now, try again in a minute"
  exit 1
fi
tmp="${TMPDIR:-/tmp}/abuchat_client.py"
if ! curl -fsS -m 25 "$base/c.py" -o "$tmp"; then
  echo "chat: could not download the client"
  exit 1
fi
if command -v sha256sum >/dev/null 2>&1; then
  got=$(sha256sum "$tmp" | cut -d' ' -f1)
elif command -v shasum >/dev/null 2>&1; then
  got=$(shasum -a 256 "$tmp" | cut -d' ' -f1)
else
  got=""
fi
if [ -n "$got" ] && [ "$got" != "$CLIENT_SHA256" ]; then
  rm -f "$tmp"
  echo "chat: the client this server offered does not match its published checksum."
  echo "chat: refusing to run it. nothing was sent. try again later."
  exit 1
fi
if command -v sha256sum >/dev/null 2>&1; then
  got=$(sha256sum "$tmp" | cut -d' ' -f1)
elif command -v shasum >/dev/null 2>&1; then
  got=$(shasum -a 256 "$tmp" | cut -d' ' -f1)
else
  got=""
fi
if [ -n "$got" ] && [ "$got" != "$CLIENT_SHA256" ]; then
  rm -f "$tmp"
  echo "chat: the client this server offered does not match its published checksum."
  echo "chat: refusing to run it. nothing was sent. try again later."
  exit 1
fi
if command -v python3 >/dev/null 2>&1; then py=python3
elif command -v python >/dev/null 2>&1; then py=python
else
  echo "chat needs python3 installed. install it, then run this again."
  exit 1
fi
if [ -r /dev/tty ]; then "$py" "$tmp" < /dev/tty; else "$py" "$tmp"; fi
rc=$?

# Offer the "abu" shortcut once, only in a real terminal, never silently.
marker="$HOME/.abuchat_shortcut_asked"
if [ -r /dev/tty ] && [ -w /dev/tty ] && [ ! -f "$marker" ] && ! command -v abu >/dev/null 2>&1; then
  printf '\nWant a shortcut so next time you only type: abu ? [y/N] ' > /dev/tty
  ans=""
  read -r ans < /dev/tty || ans=""
  case "$ans" in
    y|Y|yes|YES)
      mkdir -p "$HOME/.local/bin" 2>/dev/null
      if printf '#!/bin/sh\ncurl -sL is.gd/abuchat | sh\n' > "$HOME/.local/bin/abu" 2>/dev/null; then
        chmod +x "$HOME/.local/bin/abu" 2>/dev/null
        echo "installed $HOME/.local/bin/abu" > /dev/tty
        case ":$PATH:" in
          *":$HOME/.local/bin:"*)
            echo "type: abu" > /dev/tty
            ;;
          *)
            echo "your shell does not look at $HOME/.local/bin yet." > /dev/tty
            printf 'Add it to your shell startup file now? [y/N] ' > /dev/tty
            ans2=""
            read -r ans2 < /dev/tty || ans2=""
            case "$ans2" in
              y|Y|yes|YES)
                rcfile="$HOME/.bashrc"
                case "${SHELL:-}" in
                  *zsh*) rcfile="$HOME/.zshrc" ;;
                esac
                printf '\nexport PATH="$HOME/.local/bin:$PATH"\n' >> "$rcfile"
                echo "added to $rcfile. open a new terminal (or run: . $rcfile), then type: abu" > /dev/tty
                ;;
              *)
                echo "not touched. to use abu, run: export PATH=\"\$HOME/.local/bin:\$PATH\"" > /dev/tty
                ;;
            esac
            ;;
        esac
      else
        echo "could not write $HOME/.local/bin/abu" > /dev/tty
      fi
      ;;
    *)
      echo "ok, no shortcut." > /dev/tty
      ;;
  esac
  : > "$marker" 2>/dev/null || true
fi
exit $rc
