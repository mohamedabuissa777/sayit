#!/bin/bash
# Packs Thmanyah's letters for the program: ./letters.sh <where to>
# Their licence allows the font inside a packed program and nowhere else. So the font is never in this repo, never a file in the app,
# and comes only from the person's own download (font.thmanyah.com, into Downloads). Without it Sayit uses the Mac's own letters.
set -euo pipefail
from="${SAYIT_LETTERS:-$HOME/Downloads/Thmanyah-Font-Family/thmanyah typeface}"
[ -f "$from/thmanyahserifdisplay/otf/thmanyahserifdisplay-Black.otf" ] || { echo "no Thmanyah letters here, the Mac's own are used" >&2; exit 1; }
/usr/bin/python3 -I - "$from" "$1" <<'P'
import struct, sys, zlib
out = b""
# The same order as Letter in app/Letters.swift
for n in ["serifdisplay-Black", "serifdisplay-Light", "serifdisplay-Medium", "seriftext-Regular", "sans-Regular", "sans-Medium", "sans-Bold"]:
    fam = n.split("-")[0]
    raw = open(f"{sys.argv[1]}/thmanyah{fam}/otf/thmanyah{n}.otf", "rb").read()
    z = zlib.compressobj(9, zlib.DEFLATED, -15)
    d = z.compress(raw) + z.flush()
    out += struct.pack("<II", len(d), len(raw)) + d
key = bytes((i * 73 + 41) & 255 for i in range(256))
out = bytes(b ^ key[i & 255] for i, b in enumerate(out))
open(sys.argv[2], "wb").write(out)
P
