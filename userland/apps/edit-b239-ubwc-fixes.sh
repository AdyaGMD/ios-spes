#!/bin/sh
# b239-ubwc-fixes: UBWC tagRow 5056/10432 -> Texture::overUbwcBuffer (fdl6 offset 0 flags),
# NmbCommandBuffer UAF refcount fix, EncSlotBuf origOffset fix, and full m2v A610 kAnswers parity.
set -eu
e="$M/System/Library/Extensions/NegroniMetal.bundle"
n="$M/private/var/db/negronimetal"
src="research/hakios-metal-bridge-build/NegroniMetal-hakios"
ls -la "$e/NegroniMetal.m2v"
cat "$src" > "$e/NegroniMetal"
codesign -f -s - "$e" 2>&1 | tail -1
codesign -v "$e" && echo b239-bundle-signature-ok
: > "$n/metal.log"
chmod 666 "$n/metal.log"
rm -f "$n/strikes/"* 2>/dev/null || true
echo "installed b239-ubwc-fixes"
