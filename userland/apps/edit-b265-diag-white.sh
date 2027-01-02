#!/bin/sh
# b265-diag-white: log function constants, shader tex counts, blend state, tex_replace, and textured draws.
# Also drop SPES_HM_SKIP_SELFTEST=1 from $n/env so selftest() checks real GPU readback.
set -eu
e="$M/System/Library/Extensions/NegroniMetal.bundle"
n="$M/private/var/db/negronimetal"
src="research/hakios-metal-bridge-build/NegroniMetal-hakios"
cat "$src" > "$e/NegroniMetal"
codesign -f -s - "$e" 2>&1 | tail -1
codesign -v "$e" && echo b265-bundle-signature-ok
if [ -f "$n/env" ]; then
  grep -v '^SPES_HM_SKIP_SELFTEST=' "$n/env" > "$n/env.tmp" && mv "$n/env.tmp" "$n/env"
fi
: > "$n/metal.log"
: > "$n/hmtrace.log"
chmod 666 "$n/metal.log" "$n/hmtrace.log"
rm -f "$n/strikes/"* 2>/dev/null || true
echo "installed b265-diag-white"
