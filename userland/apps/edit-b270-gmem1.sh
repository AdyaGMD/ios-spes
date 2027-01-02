#!/bin/sh
# b270-gmem1: A/B test SPES_HM_GMEM=1 (132 KiB GMEM on Adreno 610) vs b269 (SPES_HM_GMEM=0).
set -eu
n="$M/private/var/db/negronimetal"
sed -i '' 's/^SPES_HM_GMEM=0$/SPES_HM_GMEM=1/' "$n/env"
if ! grep -q '^SPES_HM_GMEM=1$' "$n/env"; then
  echo "SPES_HM_GMEM=1" >> "$n/env"
fi
cat "$n/env"
: > "$n/metal.log"
: > "$n/hmtrace.log"
chmod 666 "$n/metal.log" "$n/hmtrace.log"
rm -f "$n/strikes/"* 2>/dev/null || true
echo "installed b270-gmem1"
