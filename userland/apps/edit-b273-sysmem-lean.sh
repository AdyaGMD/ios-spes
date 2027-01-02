#!/bin/sh
# b273-sysmem-lean: clean SPES_HM_GMEM=0 (sysmem) + SPES_HM_FETCH_LEAN=1 (lean fb-read barrier).
set -eu
n="$M/private/var/db/negronimetal"
grep -vE '^SPES_HM_(GMEM|GMEM_TUNED|GMEM_CLEAR2D|GMEM_BINNING|GMEM_SKIP_EMPTY|GMEM_TILE_WFI|GMEM_MIN_DRAWS|FETCH_LEAN|OVERLAP|PASS_SYNC)=' "$n/env" > "$n/env.tmp"
cat >> "$n/env.tmp" <<'EOF'
SPES_HM_GMEM=0
SPES_HM_FETCH_LEAN=1
EOF
mv "$n/env.tmp" "$n/env"
: > "$n/metal.log"
chmod 666 "$n/metal.log"
rm -f "$n/strikes/"* 2>/dev/null || true
cat "$n/env"
echo "installed b273-sysmem-lean"
