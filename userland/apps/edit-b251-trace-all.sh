#!/bin/sh
# b251-trace-all: maxTextureWidth2D=2436 + MTLTextureDescriptor swizzle + thread run_state/x15/x16 sampler + ufslogsecs=1.
set -eu
e="$M/System/Library/Extensions/NegroniMetal.bundle"
n="$M/private/var/db/negronimetal"
src="research/hakios-metal-bridge-build/NegroniMetal-hakios"
cat "$src" > "$e/NegroniMetal"
codesign -f -s - "$e" 2>&1 | tail -1
codesign -v "$e" && echo b251-bundle-signature-ok
: > "$n/metal.log"
: > "$n/hmtrace.log"
chmod 666 "$n/metal.log" "$n/hmtrace.log"
rm -f "$n/strikes/"* 2>/dev/null || true
echo "installed b251-trace-all"
