#!/bin/bash
# The first run as a video: tools/movie.sh <folder>. A made-up person, nothing of this Mac in it, and no sound while it records.
# It takes about a minute and a half. Needs ffmpeg, and the screen recording permission for the Terminal that starts it.
set -euo pipefail
cd "$(dirname "$0")/.."; to="${1:?where to}"; mkdir -p "$to"
t="$(mktemp -d)"; trap 'rm -rf "$t"' EXIT; letters=()
if ./letters.sh "$t/letters.bin"; then letters=(-Xlinker -sectcreate -Xlinker __TEXT -Xlinker __letters -Xlinker "$t/letters.bin"); fi
swiftc -swift-version 5 -O -D MOVIE -target arm64-apple-macosx15.0 app/*.swift tools/Movie.swift ${letters[@]+"${letters[@]}"} -o "$t/movie"
mkdir -p "$t/home"
SAYIT_HOME="$t/home" SAYIT_ASSETS="$PWD/assets" "$t/movie" --movie "$t/out"
ffmpeg -v error -y -i "$t/out/raw.mov" -i "$t/out/sound.wav" -vf "fps=60,format=yuv420p" -af "loudnorm=I=-16:TP=-1.5:LRA=14,aresample=48000" -c:v libx264 -preset slow -crf 17 -profile:v high -c:a aac -b:a 224k -shortest -movflags +faststart "$to/sayit-onboarding.mp4"
ls -la "$to/sayit-onboarding.mp4"
# The light one for the front page on GitHub: under 10 MB, and its first picture is the name, because GitHub shows the first picture until somebody presses play.
ffmpeg -nostdin -v error -y -ss 14.2 -i "$to/sayit-onboarding.mp4" -frames:v 1 "$t/name.png"
f="[0:v]fps=30,hqdn3d=3:2:5:4,scale=1440:-2:flags=lanczos[a];[1:v]scale=1440:-2:flags=lanczos[p];[a][p]overlay=enable='lt(t,0.09)',format=yuv420p[v]"
x=(-c:v libx264 -preset medium -b:v 800k -maxrate 2600k -bufsize 5200k -aq-mode 3 -passlogfile "$t/two")
ffmpeg -nostdin -v error -y -i "$to/sayit-onboarding.mp4" -i "$t/name.png" -filter_complex "$f" -map "[v]" "${x[@]}" -pass 1 -an -f null /dev/null
ffmpeg -nostdin -v error -y -i "$to/sayit-onboarding.mp4" -i "$t/name.png" -filter_complex "$f" -map "[v]" -map 0:a "${x[@]}" -pass 2 -c:a aac -b:a 112k -movflags +faststart "$to/sayit-github.mp4"
ls -la "$to/sayit-github.mp4"
