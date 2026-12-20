#!/bin/sh
# abuchat: find the live chat server and start the terminal client.
# Safe to paste from a pipe: it reopens the terminal for the chat itself.
set -u
CLIENT_SHA256="f0dc8e1bf5f1bcbaca386f4256c6007660ae6d38fac4b2106819418e2606bdaf"
SHASRC="https://chat.theabubakar.com/client.sha256"
GITHUB="https://chat.theabubakar.com/endpoint.txt"
GHFALLBACK="https://raw.githubusercontent.com/aboobakar-khan/abuchat/main/endpoint.txt"
P1="https://ntfy.sh/abuchat-7823b6dbb220/json?poll=1"
P2="https://ntfy.envs.net/abuchat-7823b6dbb220/json?poll=1"
# Last resort if every pointer is unreachable. May be stale; the pointers refresh it.
STABLE="https://chat.theabubakar.com"
BAKED="https://chat.theabubakar.com,https://pathology-office-hewlett-happy.trycloudflare.com"
stamp=$(date +%s 2>/dev/null || echo 1)

get_payload() {
  body=$(curl -fsS -m 8 "$GITHUB?t=$stamp" 2>/dev/null) || body=""
  if [ -z "$body" ]; then
    body=$(curl -fsS -m 8 "$GHFALLBACK?t=$stamp" 2>/dev/null) || body=""
  fi
  if [ -n "$body" ]; then
    printf '%s' "$body" | tr '\n' ',' | sed 's/,,*/,/g; s/,$//'
    return 0
  fi
  echo "chat: github list failed" >&2
  for p in "$P1" "$P2"; do
    body=$(curl -fsS -m 8 "$p" 2>/dev/null) || {
      echo "chat: $p failed" >&2
      continue
    }
    line=$(printf '%s' "$body" | grep -o '"message":"[^"]*"' | tail -1 | sed 's/^"message":"//; s/"$//')
    if [ -n "$line" ]; then
      printf '%s' "$line"
      return 0
    fi
    echo "chat: $p replied but had no entry in it" >&2
  done
  return 1
}

base=""
attempt=1
while [ "$attempt" -le 3 ]; do
  payload=$(get_payload) || payload=""
  if [ -n "$payload" ]; then
    for e in $STABLE $(printf '%s' "$payload" | tr ',' ' '); do
      if curl -fsS -m 8 "$e/health" >/dev/null 2>&1; then
        base="$e"
        break
      fi
      echo "chat: $e did not answer" >&2
    done
  fi
  if [ -n "$base" ]; then break; fi
  if [ "$attempt" -lt 3 ]; then
    echo "chat: attempt $attempt failed, retrying in 2s" >&2
    sleep 2
  fi
  attempt=$((attempt + 1))
done

if [ -z "$base" ]; then
  echo "chat: every pointer failed, trying the built-in address" >&2
  for e in $(printf '%s' "$BAKED" | tr ',' ' '); do
    if curl -fsS -m 8 "$e/health" >/dev/null 2>&1; then base="$e"; break; fi
  done
fi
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
  echo "[!] this client does not match the published checksum. running anyway." >&2
fi

if command -v python3 >/dev/null 2>&1; then py=python3
elif command -v python >/dev/null 2>&1; then py=python
else
  echo "chat needs python3, and this machine does not have it yet."
  case "$(uname -s 2>/dev/null)" in
    Darwin)
      echo "on a Mac, run this one line, then run the chat command again:"
      echo "  xcode-select --install"
      ;;
    Linux)
      echo "on Linux, run this one line, then run the chat command again:"
      echo "  sudo apt install -y python3    (or: sudo dnf install -y python3)"
      ;;
    *)
      echo "install python3 from https://www.python.org/downloads/ and run this again."
      ;;
  esac
  exit 1
fi
if [ -r /dev/tty ]; then ABUCHAT_BASE="$base" "$py" "$tmp" < /dev/tty; else ABUCHAT_BASE="$base" "$py" "$tmp"; fi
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
      if printf '#!/bin/sh\ncurl -sL https://chat.theabubakar.com/i | sh\n' > "$HOME/.local/bin/abu" 2>/dev/null; then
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
