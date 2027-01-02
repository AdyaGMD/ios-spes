#!/bin/sh
# b234-home-hakios27: keep maxTextureWidth2D=4096 on #1 only + dump pc/lr/fp for unmapped threads at t=2..3.6s
set -eu
e="$M/System/Library/Extensions/NegroniMetal.bundle"
n="$M/private/var/db/negronimetal"
src="research/hakios-metal-bridge-build/NegroniMetal-hakios"
cat "$src" > "$e/NegroniMetal"
codesign -f -s - "$e" 2>&1 | tail -1
codesign -v "$e" && echo hakios27-bundle-signature-ok
: > "$n/metal.log"
chmod 666 "$n/metal.log"
rm -f "$n/strikes/"* 2>/dev/null || true
echo "installed b234-home-hakios27"
