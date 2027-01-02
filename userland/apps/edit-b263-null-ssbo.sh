#!/bin/sh
# b263-null-ssbo: null SSBO descriptor for unused highest SSBO (fixed_frag_lph_cph [[buffer(8)]]),
# maxTextureWidth2D restored to 16384, hm-up loop removed; boot on production all84-phase0.img.
set -eu
e="$M/System/Library/Extensions/NegroniMetal.bundle"
n="$M/private/var/db/negronimetal"
src="research/hakios-metal-bridge-build/NegroniMetal-hakios"
cat "$src" > "$e/NegroniMetal"
codesign -f -s - "$e" 2>&1 | tail -1
codesign -v "$e" && echo b263-bundle-signature-ok
: > "$n/metal.log"
: > "$n/hmtrace.log"
chmod 666 "$n/metal.log" "$n/hmtrace.log"
rm -f "$n/strikes/"* 2>/dev/null || true
ls -la "$n/hmcache" 2>/dev/null | head -n 10 || true
echo "installed b263-null-ssbo"
