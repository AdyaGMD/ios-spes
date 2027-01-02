#!/bin/sh
# b213-home-hakios6: trace calls after tex_new #10 (fmt=25 4096x1)
set -eu
e="$M/System/Library/Extensions/NegroniMetal.bundle"
n="$M/private/var/db/negronimetal"
src="research/hakios-metal-bridge-build/NegroniMetal-hakios"
cat "$src" > "$e/NegroniMetal"
codesign -f -s - "$e" 2>&1 | tail -1
codesign -v "$e" && echo hakios6-bundle-signature-ok
: > "$n/metal.log"
chmod 666 "$n/metal.log"
rm -f "$n/strikes/"* 2>/dev/null || true
echo "installed b213-home-hakios6"
