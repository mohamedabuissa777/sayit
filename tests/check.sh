#!/bin/bash
# Builds a fresh test copy and runs every check, away from their data. SAYIT_OFFLINE=1 skips the ones that need Claude.
set -euo pipefail
cd "$(dirname "$0")/.."
t="$(mktemp -d)"; trap 'rm -rf "$t"' EXIT
letters=()
# With Thmanyah's letters when they are on this Mac. NO_LETTERS=1 checks the copy without them, like GitHub does.
if [ -z "${NO_LETTERS:-}" ] && ./letters.sh "$t/letters.bin"; then letters=(-Xlinker -sectcreate -Xlinker __TEXT -Xlinker __letters -Xlinker "$t/letters.bin"); fi
swiftc -swift-version 5 -O -target arm64-apple-macosx15.0 app/*.swift ${letters[@]+"${letters[@]}"} -o "$t/sayit"
mkdir -p "$t/home/rules" "$t/home/ear/bin" "$t/home/audio"
cp -R rules/*.txt rules/talk "$t/home/rules/"; touch "$t/home/audio/bad.wav" "$t/home/dies-once"
# A pretend ear that dies the first time, to test the retry.
cat > "$t/home/ear/bin/python" <<'P'
#!/bin/bash
h="$(cd "$(dirname "$0")/../.." && pwd)"
echo '{"ready":true}'
while read -r _; do
  [ -f "$h/dies-always" ] && exit 1
  if [ ! -f "$h/died" ]; then touch "$h/died"; exit 1; fi
  echo '{"text":"رجعت","took":0}'
done
P
chmod +x "$t/home/ear/bin/python"
said='"heard":"عايزين نعمل revert لآخر PR على الـ boss عشان عملت incident","wrote":"We want to revert the last PR on the boss because it caused an incident."'
echo '{"at":"2026-12-29T00:20:00Z","app":"Dia","mode":"english","kind":"chat","where":"app.slack.com in Dia",'"$said"',"audio":"x1.wav","took":2}' > "$t/home/history.jsonl"
echo '{"at":"2026-12-29T00:21:00Z","app":"Slack","mode":"english",'"$said"',"audio":"x2.wav","took":2}' >> "$t/home/history.jsonl"
SAYIT_HOME="$t/home" SAYIT_ASSETS="$PWD/assets" "$t/sayit" --try | tee "$t/out"
grep -q "^ALL PASS" "$t/out"
