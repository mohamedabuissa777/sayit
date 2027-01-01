#!/bin/bash
# Builds Sayit.app into ~/Applications and copies the rules in. Never overwrites their own words or about file.
# ./build.sh new   builds "Sayit New" beside it: the copy for trying the first run, with its own empty folder. Their Sayit is not touched.
set -euo pipefail
cd "$(dirname "$0")"
name="Sayit"; id_="com.aboessa.sayit"; exe="Sayit"
[ "${1:-}" = new ] && { name="Sayit New"; id_="com.aboessa.sayit.new"; exe="SayitNew"; }
# ./build.sh release   builds the app for everybody into dist/, with everything a new Mac needs inside it. Nothing installed here is touched.
release=""; [ "${1:-}" = release ] && { release=1; SAYIT_APPS="$PWD/dist"; SAYIT_HOME="$(mktemp -d)"; }
keys="$HOME/Library/Application Support/Sayit"  # the signature is the same for both
data="${SAYIT_HOME:-$HOME/Library/Application Support/$name}"
apps="${SAYIT_APPS:-$HOME/Applications}"
app="$apps/$name.app"
version="${SAYIT_VERSION:-$(cat VERSION)}"
work="$(mktemp -d)"; releases="${SAYIT_RELEASES:-}"
number="$(git rev-list --count HEAD 2>/dev/null || echo 1)"; [ -n "$release" ] && number="$version"
mkdir -p "$work/Sayit.app/Contents/MacOS" "$work/Sayit.app/Contents/Resources" "$data/rules" "$apps"
chmod 700 "$data"
cat > "$work/Sayit.app/Contents/Info.plist" <<P
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>$id_</string>
<key>CFBundleName</key><string>$name</string>
<key>CFBundleExecutable</key><string>$exe</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleIconFile</key><string>Sayit</string>
<key>CFBundleShortVersionString</key><string>$version</string>
<key>CFBundleVersion</key><string>$number</string>
<key>LSMinimumSystemVersion</key><string>15.0</string>
<key>LSUIElement</key><true/>
<key>NSMicrophoneUsageDescription</key><string>Sayit listens only after you press your talk keys, and turns your Arabic into English.</string>
</dict></plist>
P
# Only the released app looks for a newer one. SAYIT_RELEASES is for trying that out.
if [ -n "$release$releases" ]; then
  plutil -insert SayitReleases -string "${releases:-https://github.com/mohamedabuissa777/sayit/releases/latest}" "$work/Sayit.app/Contents/Info.plist"
  sed "s|Sayit\\.app|$name.app|g" install.sh > "$work/Sayit.app/Contents/Resources/install.sh"
  case "$releases" in http://localhost*) plutil -insert NSAppTransportSecurity -json '{"NSAllowsLocalNetworking":true}' "$work/Sayit.app/Contents/Info.plist";; esac
fi
letters=()
if ./letters.sh "$work/letters.bin"; then letters=(-Xlinker -sectcreate -Xlinker __TEXT -Xlinker __letters -Xlinker "$work/letters.bin"); fi
swiftc -swift-version 5 -O -target arm64-apple-macosx15.0 app/*.swift ${letters[@]+"${letters[@]}"} -o "$work/Sayit.app/Contents/MacOS/$exe"
cp -R assets/themes assets/fonts assets/CREDITS.md assets/OTTO-LICENSE.txt "$work/Sayit.app/Contents/Resources/"
if [ ! -f assets/Sayit.icns ]; then
  "$work/Sayit.app/Contents/MacOS/Sayit" --icon "$work/icon.png"
  mkdir "$work/Sayit.iconset"
  for s in 16 32 128 256 512; do
    sips -z $s $s "$work/icon.png" --out "$work/Sayit.iconset/icon_${s}x$s.png" >/dev/null
    sips -z $((s*2)) $((s*2)) "$work/icon.png" --out "$work/Sayit.iconset/icon_${s}x$s@2x.png" >/dev/null
  done
  iconutil -c icns "$work/Sayit.iconset" -o assets/Sayit.icns
  cp "$work/icon.png" assets/icon.png
fi
cp assets/Sayit.icns "$work/Sayit.app/Contents/Resources/"
if [ "$name" != Sayit ] || [ -n "$release" ]; then
  # A new Mac gets the rules and the ear's program from inside the app.
  r="$work/Sayit.app/Contents/Resources"; mkdir -p "$r/rules" "$r/ear"
  cp rules/english.txt rules/spoken.txt rules/styles.txt rules/edit.txt rules/words.txt rules/about.txt "$r/rules/"; cp -R rules/talk "$r/rules/"
  if [ -f tools/public.sed ]; then sed -i '' -f tools/public.sed "$r"/rules/*.txt "$r"/rules/talk/*.txt; fi
  cp ear/ear.py ear/voice.py ear/requirements.txt ear/get.sh "$r/ear/"
  if [ -f tools/private-words.txt ] && grep -rliaEf tools/private-words.txt "$r/rules" "$r/ear"; then echo "Stopped: something private is in the files above"; exit 1; fi
fi

mkdir -p "$keys"; chmod 700 "$keys"
# One fixed signature, so macOS keeps the microphone and Accessibility permission after a rebuild.
kc="$keys/sign.keychain-db"
if [ ! -f "$kc" ]; then
  pw="$(uuidgen)"; (umask 077; echo "$pw" > "$keys/sign.pw")
  printf '[req]\ndistinguished_name=d\nx509_extensions=e\nprompt=no\n[d]\nCN=Sayit Local\n[e]\nkeyUsage=critical,digitalSignature\nextendedKeyUsage=critical,codeSigning\nbasicConstraints=critical,CA:false\n' > "$work/c.cnf"
  /usr/bin/openssl req -x509 -newkey rsa:2048 -nodes -days 3650 -config "$work/c.cnf" -keyout "$work/k.pem" -out "$work/c.pem" 2>/dev/null
  /usr/bin/openssl pkcs12 -export -inkey "$work/k.pem" -in "$work/c.pem" -out "$work/c.p12" -passout "pass:$pw"
  security create-keychain -p "$pw" "$kc"
  security import "$work/c.p12" -k "$kc" -P "$pw" -T /usr/bin/codesign >/dev/null
  security set-key-partition-list -S apple-tool:,apple: -s -k "$pw" "$kc" >/dev/null
fi
security unlock-keychain -p "$(cat "$keys/sign.pw")" "$kc"
id="$(security find-certificate -c "Sayit Local" -Z "$kc" | awk '/SHA-1/{print $3}')"
# codesign only sees keychains on the search list: add ours for this one command, then put their list back.
login="$HOME/Library/Keychains/login.keychain-db"
trap 'security list-keychains -d user -s "$login"' EXIT
security list-keychains -d user -s "$login" "$kc"
codesign --force --sign "$id" --keychain "$kc" --identifier "$id_" "$work/Sayit.app"
codesign --verify --strict "$work/Sayit.app"

if [ "$name" = Sayit ] && [ -z "$release" ]; then
cp ear/ear.py ear/voice.py "$data/"
cp rules/english.txt rules/spoken.txt rules/styles.txt rules/edit.txt "$data/rules/"
rm -rf "$data/rules/talk"; cp -R rules/talk "$data/rules/talk"
for f in words about; do [ -f "$data/rules/$f.txt" ] || cp "rules/$f.txt" "$data/rules/$f.txt"; done
fi
[ "$apps" = "$HOME/Applications" ] && { pkill -x "$exe" 2>/dev/null || true; }
rm -rf "$app"; mv "$work/Sayit.app" "$app"; rm -rf "$work"
echo "built $app"
