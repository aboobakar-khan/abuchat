#!/bin/sh
# abuchat: find the live chat server and start the terminal client.
# Safe to paste from a pipe: it reopens the terminal for the chat itself.
set -u
CLIENT_SHA256="1c292c297bec8e81f16da917a6a1cb746be0835a0f5e39de5457d6584fab5e20"
SHASRC="https://raw.githubusercontent.com/aboobakar-khan/abuchat/main/client.sha256"
# Last resort if every pointer is unreachable. May be stale; the pointers are refreshed.
BAKED="https://pathology-office-hewlett-happy.trycloudflare.com,https://413c9f66bfdf703f-130-210-13-49.serveousercontent.com"
GITHUB="https://raw.githubusercontent.com/aboobakar-khan/abuchat/main/endpoint.txt"
P1="https://ntfy.sh/abuchat-7823b6dbb220/json?poll=1"
P2="https://ntfy.envs.net/abuchat-7823b6dbb220/json?poll=1"

payload=""
stamp=$(date +%s 2>/dev/null || echo 1)

# 1) the plain list on GitHub (fresh copy every time)
body=$(curl -fsS -m 8 "$GITHUB?t=$stamp" 2>/dev/null) || {
  echo "chat: github lookup failed, trying the next pointer" >&2
  body=""
}
if [ -n "$body" ]; then
  payload=$(printf '%s' "$body" | tr '\n' ',' | sed 's/,,*/,/g; s/,$//')
fi

# 2) the two independent ntfy hosts
if [ -z "$payload" ]; then
  for p in "$P1" "$P2"; do
    body=$(curl -fsS -m 8 "$p" 2>/dev/null) || {
      echo "chat: $p failed, trying the next pointer" >&2
      continue
    }
    line=$(printf '%s' "$body" | grep -o '"message":"[^"]*"' | tail -1 | sed 's/^"message":"//; s/"$//')
    if [ -n "$line" ]; then payload="$line"; break; fi
    echo "chat: $p replied but had no entry in it" >&2
  done
fi

# 3) the address built into this script
if [ -z "$payload" ]; then
  echo "chat: every pointer is unreachable, trying the built-in server address" >&2
  payload="$BAKED"
fi

base=""
for e in $(printf '%s' "$payload" | tr ',' ' '); do
  if curl -fsS -m 8 "$e/health" >/dev/null 2>&1; then base="$e"; break; fi
  echo "chat: $e did not answer" >&2
done
if [ -z "$base" ]; then
  echo "chat: no server answered. try again in a minute; if it keeps failing, tell abu."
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
allowed=$(curl -fsS -m 8 "$SHASRC?t=$stamp" 2>/dev/null | tr -d '\r')
[ -z "$allowed" ] && allowed="$CLIENT_SHA256"
ok=0
for h in $allowed $CLIENT_SHA256; do
  if [ "$got" = "$h" ]; then ok=1; fi
done
if [ -n "$got" ] && [ "$ok" -eq 0 ]; then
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
                echo 'not touched. to use abu, run: export PATH="$HOME/.local/bin:$PATH"' > /dev/tty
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
