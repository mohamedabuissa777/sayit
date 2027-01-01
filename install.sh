#!/bin/bash
# Installs Sayit, or updates it:  curl -fsSL https://raw.githubusercontent.com/mohamedabuissa777/sayit/main/install.sh | bash
# It gets the app of the newest release, checks that it is whole and really from the maker, and puts it in ~/Applications. It asks for no password and changes nothing else.
set -euo pipefail
from="${SAYIT_FROM:-https://github.com/mohamedabuissa777/sayit/releases/latest/download}"
apps="${SAYIT_APPS:-$HOME/Applications}"
maker="ee72a80d910a436d4ac929285ff2277933b117eb"   # the signature every release carries. Your own build has another one
stop() { printf '\nStopped: %s\n' "$1" >&2; exit 1; }

main() {
  [ "$(uname -s)" = Darwin ] || stop "Sayit is a Mac app."
  [ "$(uname -m)" = arm64 ] || stop "Sayit needs a Mac with an Apple chip (M1 or later)."
  [ "$(sw_vers -productVersion | cut -d. -f1)" -ge 15 ] || stop "Sayit needs macOS 15 or later."
  local t app="$apps/Sayit.app"; t="$(mktemp -d)"; trap 'rm -rf "'"$t"'"' EXIT
  echo "Getting Sayit"
  curl -fsSL --retry 3 "$from/Sayit.zip" -o "$t/Sayit.zip" || stop "The download did not work. Check your internet and try again."
  curl -fsSL --retry 3 "$from/Sayit.zip.sha256" -o "$t/sum" || stop "The download did not work. Check your internet and try again."
  [ "$(shasum -a 256 "$t/Sayit.zip" | cut -d' ' -f1)" = "$(cut -d' ' -f1 "$t/sum")" ] || stop "The file did not arrive whole. Try again."
  /usr/bin/ditto -x -k "$t/Sayit.zip" "$t/new"
  codesign --verify --strict -R="certificate leaf = H\"$maker\"" "$t/new/Sayit.app" 2>/dev/null || stop "This app does not carry the signature of Sayit. Nothing was changed."
  mkdir -p "$apps"
  # The old one goes only when the new one is ready, and comes back when something goes wrong.
  if [ -d "$app" ]; then
    # -a: when Sayit updates itself, it is the one that started this script, and it has to close too.
    pkill -a -f "^$app/Contents/MacOS/" || true
    for _ in $(seq 1 50); do pgrep -a -f "^$app/Contents/MacOS/" >/dev/null || break; sleep 0.1; done
    mv "$app" "$t/old.app"
  fi
  if ! mv "$t/new/Sayit.app" "$app"; then
    if [ -d "$t/old.app" ]; then mv "$t/old.app" "$app"; fi
    stop "Sayit could not be put into $apps."
  fi
  echo "Sayit $(defaults read "$app/Contents/Info.plist" CFBundleShortVersionString) is in $apps"
  if [ -z "${SAYIT_QUIET:-}" ]; then
    open "$app"
    echo "It is opening. The first time it also gets the part that hears you, 1.7 GB: Sayit shows how far that is, and your talk key works when it is here."
  fi
}
main   # the whole file is read before anything happens, so a broken connection cannot run half of it
