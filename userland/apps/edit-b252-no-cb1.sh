#!/bin/sh
# b252-no-cb1: maxTextureWidth2D=2436, skip cb #1 commit (submission 2053) to acquit/convict libhakios-metal.a GPU submit.
set -eu
e="$M/System/Library/Extensions/NegroniMetal.bundle"
n="$M/private/var/db/negronimetal"
src="research/hakios-metal-bridge-build/NegroniMetal-hakios"
cat "$src" > "$e/NegroniMetal"
codesign -f -s - "$e" 2>&1 | tail -1
codesign -v "$e" && echo b252-bundle-signature-ok
: > "$n/metal.log"
: > "$n/hmtrace.log"
chmod 666 "$n/metal.log" "$n/hmtrace.log"
rm -f "$n/strikes/"* 2>/dev/null || true
echo "installed b252-no-cb1"
