#!/bin/sh
# b248-mtw-1024: bisect maxTextureWidth2D=1024 with ufslogsecs=1.
set -eu
e="$M/System/Library/Extensions/NegroniMetal.bundle"
n="$M/private/var/db/negronimetal"
src="research/hakios-metal-bridge-build/NegroniMetal-hakios"
cat "$src" > "$e/NegroniMetal"
codesign -f -s - "$e" 2>&1 | tail -1
codesign -v "$e" && echo b248-bundle-signature-ok
: > "$n/metal.log"
: > "$n/hmtrace.log"
chmod 666 "$n/metal.log" "$n/hmtrace.log"
rm -f "$n/strikes/"* 2>/dev/null || true
echo "installed b248-mtw-1024"
