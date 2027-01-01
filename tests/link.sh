#!/bin/bash
# The sandbox for linking: many pretend Macs, each with Claude Code or Codex in another place, signed in or not, and what Sayit makes of each.
#   tests/link.sh [times]     every case, that many times (3 when nothing is said). It changes nothing on this Mac and signs nobody in or out.
# A pretend Mac is a home folder. CFFIXED_USER_HOME shows it to Sayit. A pretend HOME makes the real program signed out without touching the real sign-in.
# It needs the real `claude` and `codex` on this Mac, cases of a missing one are left out.
set -uo pipefail
cd "$(dirname "$0")/.."
times="${1:-3}"; t="$(mktemp -d)"; trap 'rm -rf "$t"' EXIT
real() { /usr/bin/python3 -I -c "import os,sys;p=os.path.expanduser(sys.argv[1]);print(os.path.realpath(p) if os.path.exists(p) else '')" "$1"; }
claude="${SAYIT_CLAUDE:-$(real ~/.local/bin/claude)}"; codex="${SAYIT_CODEX:-$(real ~/.local/bin/codex)}"
swiftc -swift-version 5 -O -target arm64-apple-macosx15.0 app/*.swift -o "$t/sayit" 2>/dev/null || { echo "Sayit does not build"; exit 1; }
bad=0; n=0
# SAYIT_SIGNED=no: on a Mac where nobody is signed in, only the signed-out cases make sense.
signed="in out"; [ "${SAYIT_SIGNED:-}" = no ] && signed="out"

# make <name> <program> <place under the home>: a pretend Mac with that one program in that one place
make() { local h="$t/$1/home"; mkdir -p "$h" "$(dirname "$h/$3")"; ln -s "$2" "$h/$3"; }
# look <name> <in|out> : what the doctor says there. "in" keeps the real sign-in, "out" is a Mac where nobody signed in.
look() {
  local h="$t/$1/home" home="$HOME"; mkdir -p "$h"; [ "$2" = out ] && home="$h"
  env -i PATH=/usr/bin:/bin USER="$USER" HOME="$home" CFFIXED_USER_HOME="$h" SAYIT_HOME="$t/$1/data" SAYIT_ASSETS="$PWD/assets" "$t/sayit" --doctor 2>/dev/null
}
# want <name> <in|out> <Claude|ChatGPT> <words the line must hold>
want() {
  local got; got="$(look "$1" "$2" | grep "^$3:")"; n=$((n+1))
  if [[ "$got" == *"$4"* ]]; then printf 'ok    %-34s %-3s %s\n' "$1" "$2" "${got:0:118}"; else printf 'FAIL  %-34s %-3s wanted "%s", got: %s\n' "$1" "$2" "$4" "$got"; bad=$((bad+1)); fi
}
app="Library/Application Support/Claude"; in="claude.app/Contents/MacOS/claude"
mkdir -p "$t/empty/home"
if [ -n "$claude" ]; then
  make installer "$claude" .local/bin/claude
  make nvm "$claude" .nvm/versions/node/v22.11.0/bin/claude
  make claude-app-today "$claude" "$app/claude-code-fixed/a/$in"
  make claude-app-before-december "$claude" "$app/claude-code/2.1.326/abc123/$in"
  make cursor "$claude" .cursor/extensions/anthropic.claude-code-2.1.300-darwin-arm64/resources/native-binary/claude
  # Only their shell knows where it is.
  make only-the-shell "$claude" tools/bin/claude; echo 'export PATH="$HOME/tools/bin:$PATH"' > "$t/only-the-shell/home/.zshrc"
  # The same, for somebody whose line stands in the file of bash.
  make only-bash "$claude" tools/bin/claude; echo 'export PATH="$HOME/tools/bin:$PATH"' > "$t/only-bash/home/.bash_profile"
  # A leftover that does not start lies where the installer puts it. The copy in the app is good.
  make leftover "$claude" "$app/claude-code-fixed/a/$in"; mkdir -p "$t/leftover/home/.local/bin"; printf '#!/bin/bash\nexit 1\n' > "$t/leftover/home/.local/bin/claude"; chmod +x "$t/leftover/home/.local/bin/claude"
fi
if [ -n "$codex" ]; then
  make codex-installer "$codex" .local/bin/codex
  make chatgpt-app "$codex" Applications/ChatGPT.app/Contents/Resources/codex-cli/bin/codex
  make codex-in-vscode "$codex" .vscode/extensions/openai.chatgpt-26.5.1/bin/macos-aarch64/codex
fi
for r in $(seq 1 "$times"); do
  echo "--- round $r"
  want empty out Claude "Claude Code not found"
  want empty out ChatGPT "Codex not found"
  if [ -n "$claude" ]; then
    for s in $signed; do
      yes="Signed in: yes"; [ "$s" = out ] && yes="Signed in: no"
      want installer $s Claude "found as terminal at ~/.local/bin/claude. $yes"
      want nvm $s Claude "found as terminal at ~/.nvm/versions/node/v22.11.0/bin/claude. $yes"
      want claude-app-today $s Claude "found as app at ~/$app/claude-code-fixed/a/$in. $yes"
      want claude-app-before-december $s Claude "found as app at ~/$app/claude-code/2.1.326/abc123/$in. $yes"
      want cursor $s Claude "found as editor at ~/.cursor/extensions/"
      want leftover $s Claude "found as app at ~/$app/claude-code-fixed/a/$in. $yes"
    done
    want only-the-shell out Claude "found as shell at"
    want only-bash out Claude "found as shell at"
  fi
  if [ -n "$codex" ]; then
    for s in $signed; do
      yes="Signed in: yes"; [ "$s" = out ] && yes="Signed in: no"
      want codex-installer $s ChatGPT "found as terminal at ~/.local/bin/codex. $yes"
      want chatgpt-app $s ChatGPT "found as app at ~/Applications/ChatGPT.app/Contents/Resources/codex-cli/bin/codex. $yes"
      want codex-in-vscode $s ChatGPT "found as editor at ~/.vscode/extensions/"
    done
  fi
done
echo; [ "$bad" = 0 ] && echo "ALL $n CASES PASS" || { echo "$bad of $n FAILED"; exit 1; }
