#!/bin/bash
# Gets the ear: Python and the two speech models. Safe to run again, it goes on where it stopped.
# It talks to the app in lines: "P 37" how far, "W" it waits for the internet, "E text" it cannot go on.
set -uo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
data="${SAYIT_HOME:-$HOME/Library/Application Support/Sayit}"
model="$data/models/cohere-2-4bit"; repo="orangepark/cohere-transcribe-2.0-mlx-4bit"
rev="cbf60fbab8e535e59adde56754a8700853b2679a"; sum="cf601fac8ece9f0ee64e2d8a8ccced26b70aba9028de152688dbeb4d9afd02c8"
stop() { echo "E $1"; exit 1; }
[ "$(uname -m)" = arm64 ] || stop "Sayit needs a Mac with an Apple chip (M1 or later)"
[ "$(sw_vers -productVersion | cut -d. -f1)" -ge 15 ] || stop "Sayit needs macOS 15 or later"
free=$(df -g "$HOME" | awk 'NR==2{print $4}'); [ "$free" -ge 4 ] || stop "It needs 4 GB of free space, there is $free"
mkdir -p "$data/models"; chmod 700 "$data"
echo "P 1"
if ! command -v uv >/dev/null; then
  curl -LsSf --max-time 120 https://astral.sh/uv/install.sh | env UV_NO_MODIFY_PATH=1 sh >/dev/null 2>&1 || { echo W; exit 1; }
fi
[ -x "$data/ear/bin/python" ] || uv venv -q --python 3.12 "$data/ear" || { echo W; exit 1; }
echo "P 3"
uv pip install -q --python "$data/ear/bin/python" -r "$here/requirements.txt" || { echo W; exit 1; }
echo "P 8"
whole() { [ -f "$1" ] && [ "$(shasum -a 256 "$1" | cut -d' ' -f1)" = "$2" ]; }
vox="$data/models/voxlock"; mkdir -p "$vox"
for v in enroll:81f305c9b7a32f13d1401f53bb4c6301826a607c9e807e60912f36ef1b9fae29 chunk_int8:c50ffdc8d723fd4f91cb08889f3d0143491f95967b705f35c444a0b4afe88172; do
  f="$vox/${v%%:*}.onnx"
  whole "$f" "${v##*:}" && continue
  curl -fsSL --speed-limit 5000 --speed-time 30 "https://huggingface.co/arbazsiddiqui/voxlock/resolve/2413b292bc2c337bfc19a9802aaf3e011e68e9c4/onnx/v2/${v%%:*}.onnx" -o "$f.part" && whole "$f.part" "${v##*:}" && mv "$f.part" "$f" || { echo W; exit 1; }
done
echo "P 12"
from="https://huggingface.co/$repo/resolve/$rev"
if ! whole "$model/model.safetensors" "$sum"; then
  mkdir -p "$model"
  list=$(curl -fsSL --max-time 60 "https://huggingface.co/api/models/$repo/revision/$rev") || { echo W; exit 1; }
  for f in $(echo "$list" | grep -o '"rfilename":"[^"]*"' | cut -d'"' -f4 | grep -v -e '^model.safetensors$' -e '^.gitattributes$'); do
    [ -s "$model/$f" ] && continue
    mkdir -p "$(dirname "$model/$f")"; curl -fsSL --max-time 120 "$from/$f" -o "$model/$f.part" && mv "$model/$f.part" "$model/$f" || { echo W; exit 1; }
  done
  # Eight pieces at once, each goes on where it stopped.
  parts="$data/models/parts"; mkdir -p "$parts"; n=8
  size=$(curl -fsSIL --max-time 60 "$from/model.safetensors" | tr -d '\r' | awk 'tolower($1)=="content-length:"{s=$2} END{print s}'); [ -n "$size" ] || { echo W; exit 1; }
  step=$(( (size + n - 1) / n )); trap 'kill $(jobs -p) 2>/dev/null' EXIT TERM INT
  for i in $(seq 0 $((n-1))); do (
    a=$((i*step)); b=$((a+step-1)); [ $b -ge "$size" ] && b=$((size-1))
    for _ in $(seq 1 6); do
      have=$(stat -f %z "$parts/$i" 2>/dev/null || echo 0); [ "$have" -ge $((b-a+1)) ] && break
      curl -sL --speed-limit 5000 --speed-time 20 -r $((a+have))-$b "$from/model.safetensors" >> "$parts/$i" || sleep 2
    done ) & done
  before=-1; still=0
  while [ -n "$(jobs -rp)" ]; do
    got=$(cat "$parts"/* 2>/dev/null | wc -c | tr -d ' ')
    [ "$got" = "$before" ] && still=$((still+1)) || still=0
    [ $still -ge 6 ] && echo W || echo "P $(( 12 + got * 86 / size ))"
    before=$got; sleep 1
  done
  got=$(cat "$parts"/* | wc -c | tr -d ' '); [ "$got" -ge "$size" ] || { echo W; exit 1; }
  for i in $(seq 0 $((n-1))); do cat "$parts/$i"; done > "$model/model.part"
  whole "$model/model.part" "$sum" || { rm -rf "$parts" "$model/model.part"; echo W; exit 1; }
  mv "$model/model.part" "$model/model.safetensors"; rm -rf "$parts"
fi
echo "P 100"
