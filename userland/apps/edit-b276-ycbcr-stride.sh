#!/bin/sh
# b276-ycbcr-stride: pass plane-0 luma offset/rowBytes to Texture::wrapTwoPlanes (fixes 420f 4x stride + 420v 1924 refused).
# Keeps temporary Instagram Stage 5 launch plist for verification; removed right after in b277-clean.
set -eu
e="$M/System/Library/Extensions/NegroniMetal.bundle"
n="$M/private/var/db/negronimetal"
src="research/hakios-metal-bridge-build/NegroniMetal-hakios"
cat "$src" > "$e/NegroniMetal"
codesign -f -s - "$e" 2>&1 | tail -1
codesign -v "$e" && echo b276-bundle-signature-ok
: > "$n/metal.log"
chmod 666 "$n/metal.log"
rm -f "$n/strikes/"* 2>/dev/null || true
echo "installed b276-ycbcr-stride"
