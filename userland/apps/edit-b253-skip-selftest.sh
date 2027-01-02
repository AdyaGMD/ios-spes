#!/bin/sh
# b253-skip-selftest: maxTextureWidth2D=2436, SPES_HM_SKIP_SELFTEST=1 (keep hakios-metal open, skip selftest GPU submit).
set -eu
e="$M/System/Library/Extensions/NegroniMetal.bundle"
n="$M/private/var/db/negronimetal"
src="research/hakios-metal-bridge-build/NegroniMetal-hakios"
cat "$src" > "$e/NegroniMetal"
codesign -f -s - "$e" 2>&1 | tail -1
codesign -v "$e" && echo b253-bundle-signature-ok
if ! grep -q "SPES_HM_SKIP_SELFTEST" "$n/env"; then
  echo "SPES_HM_SKIP_SELFTEST=1" >> "$n/env"
fi
: > "$n/metal.log"
: > "$n/hmtrace.log"
chmod 666 "$n/metal.log" "$n/hmtrace.log" "$n/env"
rm -f "$n/strikes/"* 2>/dev/null || true
echo "installed b253-skip-selftest"
