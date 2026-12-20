#!/usr/bin/env bash
# abuchat endpoint watch.
# Probes every address the installer knows about, keeps endpoint.txt pointing at
# live servers (the stable name always stays first), writes status.json, and
# keeps exactly one open issue while nothing answers.
set -u

STABLE="https://chat.theabubakar.com"
NTFY=(
  "https://ntfy.sh/abuchat-7823b6dbb220/json?poll=1"
  "https://ntfy.envs.net/abuchat-7823b6dbb220/json?poll=1"
)
MAX_DIRECT=4

probe() {
  if curl -fsS -m 8 -o /dev/null "$1/health"; then echo yes; else echo no; fi
}

CAND=()
while IFS= read -r u; do
  u=$(printf '%s' "$u" | tr -d ' \r')
  [ -n "$u" ] && CAND+=("$u")
done < <(grep -E '^https?://' endpoint.txt 2>/dev/null)

for p in "${NTFY[@]}"; do
  body=$(curl -fsS -m 8 "$p" 2>/dev/null) || continue
  line=$(printf '%s' "$body" | grep -o '"message":"[^"]*"' | tail -1 | sed 's/^"message":"//; s/"$//')
  [ -n "$line" ] || continue
  while IFS= read -r u; do
    u=$(printf '%s' "$u" | tr -d ' \r')
    [ -n "$u" ] && CAND+=("$u")
  done < <(printf '%s' "$line" | tr ',' '\n')
done

UNIQ=()
add() {
  local u="$1" x
  [ -n "$u" ] || return 0
  for x in "${UNIQ[@]:-}"; do [ "$x" = "$u" ] && return 0; done
  UNIQ+=("$u")
}
add "$STABLE"
for u in "${CAND[@]:-}"; do add "$u"; done

CHECKS=""
LIVE_DIRECT=()
STABLE_OK="no"
for u in "${UNIQ[@]}"; do
  ok=$(probe "$u")
  echo "probe $u -> $ok"
  [ -n "$CHECKS" ] && CHECKS="$CHECKS,"
  CHECKS="$CHECKS{\"url\":\"$u\",\"ok\":\"$ok\"}"
  if [ "$u" = "$STABLE" ]; then
    STABLE_OK="$ok"
  elif [ "$ok" = "yes" ]; then
    LIVE_DIRECT+=("$u")
  fi
done

{
  printf '%s\n' "$STABLE"
  n=0
  for u in "${LIVE_DIRECT[@]:-}"; do
    [ -n "$u" ] || continue
    [ "$n" -ge "$MAX_DIRECT" ] && break
    printf '%s\n' "$u"
    n=$((n+1))
  done
} > endpoint.txt.new
if cmp -s endpoint.txt.new endpoint.txt; then
  rm -f endpoint.txt.new
  echo "endpoint.txt unchanged"
else
  mv endpoint.txt.new endpoint.txt
  echo "endpoint.txt updated"
fi

ANY="no"
if [ "$STABLE_OK" = "yes" ] || [ "${#LIVE_DIRECT[@]}" -gt 0 ]; then ANY="yes"; fi
NOW=$(date -u +%Y-%m-%dT%H:%M:%SZ)
cat > status.json <<JSON
{"checked_at":"$NOW","stable":{"url":"$STABLE","ok":"$STABLE_OK"},"any_live":"$ANY","checked":[$CHECKS]}
JSON
echo "any_live=$ANY stable=$STABLE_OK"

git config user.name "abuchat watcher"
git config user.email "actions@users.noreply.github.com"
if ! git diff --quiet -- endpoint.txt status.json; then
  git add endpoint.txt status.json
  git commit -m "watch: endpoint list refresh $NOW"
  git push
else
  echo "nothing to commit"
fi

TITLE="abuchat: no live endpoint"
OPEN=$(gh issue list --state open --search "$TITLE in:title" --json number --jq '.[0].number // empty' 2>/dev/null)
if [ "$ANY" = "no" ]; then
  BODY="Checked at $NOW and nothing answered. chat.theabubakar.com returns 503 until a tunnel comes back.

Probes: $CHECKS

Restart the bot's tunnels (cloudflared quick tunnel / localhost.run); the next watch run finds the new address on ntfy and rewrites endpoint.txt."
  if [ -n "$OPEN" ]; then
    gh issue comment "$OPEN" --body "$BODY"
  else
    gh issue create --title "$TITLE" --body "$BODY"
  fi
else
  if [ -n "$OPEN" ]; then
    gh issue close "$OPEN" --comment "Live again at $NOW."
  fi
fi
