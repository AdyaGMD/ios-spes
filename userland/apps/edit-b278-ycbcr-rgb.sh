#!/bin/sh
# b278-ycbcr-rgb: RGBA8 backing + seed-cached BT.601/BT.709 NV12->RGBA8 conversion for MTLPixelFormatYCBCR8_420_2P (500).
# Keeps temporary Instagram Stage 5 launch plist for verification; removed right after in b279-clean.
set -eu
e="$M/System/Library/Extensions/NegroniMetal.bundle"
n="$M/private/var/db/negronimetal"
src="research/hakios-metal-bridge-build/NegroniMetal-hakios"
cat "$src" > "$e/NegroniMetal"
codesign -f -s - "$e" 2>&1 | tail -1
codesign -v "$e" && echo b278-bundle-signature-ok
: > "$n/metal.log"
chmod 666 "$n/metal.log"
rm -f "$n/strikes/"* 2>/dev/null || true
echo "installed b278-ycbcr-rgb"
