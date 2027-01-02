#!/bin/sh
# b277-ycbcr-swz: zero-copy (R=Cr, G=Y, B=Cb, A=1) swizzle on YCbCr8_420_2P to match CoreAnimation's YCbCr->RGB shader.
# Keeps temporary Instagram Stage 5 launch plist for verification; removed right after in b278-clean.
set -eu
e="$M/System/Library/Extensions/NegroniMetal.bundle"
n="$M/private/var/db/negronimetal"
src="research/hakios-metal-bridge-build/NegroniMetal-hakios"
cat "$src" > "$e/NegroniMetal"
codesign -f -s - "$e" 2>&1 | tail -1
codesign -v "$e" && echo b277-bundle-signature-ok
: > "$n/metal.log"
chmod 666 "$n/metal.log"
rm -f "$n/strikes/"* 2>/dev/null || true
echo "installed b277-ycbcr-swz"
