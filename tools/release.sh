#!/bin/bash
# Makes the two files of a release in dist/: Sayit.zip and its checksum. It uploads nothing.
# After that, and only with the owner's yes:  gh release create v$(cat VERSION) dist/Sayit.zip dist/Sayit.zip.sha256 --notes-file <notes>
set -euo pipefail
cd "$(dirname "$0")/.."
./build.sh release
cd dist && rm -f Sayit.zip Sayit.zip.sha256
/usr/bin/ditto -c -k --keepParent Sayit.app Sayit.zip
shasum -a 256 Sayit.zip > Sayit.zip.sha256
ls -la Sayit.zip; cat Sayit.zip.sha256
