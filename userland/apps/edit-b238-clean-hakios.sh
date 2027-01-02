#!/bin/sh
# b238-clean-hakios: clean b215-equivalent NegroniMetal-hakios (all temporary hm-fe/hm-mtw/hm-hb/sleep edits reverted)
set -eu
e="$M/System/Library/Extensions/NegroniMetal.bundle"
n="$M/private/var/db/negronimetal"
src="research/hakios-metal-bridge-build/NegroniMetal-hakios"
ls -la "$e/NegroniMetal.m2v"
cat "$src" > "$e/NegroniMetal"
codesign -f -s - "$e" 2>&1 | tail -1
codesign -v "$e" && echo b238-bundle-signature-ok
: > "$n/metal.log"
chmod 666 "$n/metal.log"
rm -f "$n/strikes/"* 2>/dev/null || true
echo "installed b238-clean-hakios"
