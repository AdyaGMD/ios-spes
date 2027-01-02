#!/bin/sh
# b271-clean: strip temporary debug tracing, wire two-plane YCbCr wrapSurface, restore SPES_HM_GMEM=0.
set -eu
e="$M/System/Library/Extensions/NegroniMetal.bundle"
n="$M/private/var/db/negronimetal"
src="research/hakios-metal-bridge-build/NegroniMetal-hakios"
cat "$src" > "$e/NegroniMetal"
codesign -f -s - "$e" 2>&1 | tail -1
codesign -v "$e" && echo b271-bundle-signature-ok
sed -i '' 's/^SPES_HM_GMEM=1$/SPES_HM_GMEM=0/' "$n/env"
if ! grep -q '^SPES_HM_GMEM=0$' "$n/env"; then
  echo "SPES_HM_GMEM=0" >> "$n/env"
fi
rm -f "$n/hmtrace.log"
: > "$n/metal.log"
chmod 666 "$n/metal.log"
rm -f "$n/strikes/"* 2>/dev/null || true
cat "$n/env"
echo "installed b271-clean"
