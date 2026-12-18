#!/bin/sh
# abuchat: find the live chat server and start the terminal client.
# Safe to paste from a pipe: it reopens the terminal for the chat itself.
set -u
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
if command -v python3 >/dev/null 2>&1; then py=python3
elif command -v python >/dev/null 2>&1; then py=python
else
  echo "chat needs python3 installed. install it, then run this again."
  exit 1
fi
if [ -r /dev/tty ]; then exec "$py" "$tmp" < /dev/tty; else exec "$py" "$tmp"; fi
