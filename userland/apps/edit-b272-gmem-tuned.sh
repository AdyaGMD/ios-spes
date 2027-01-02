#!/bin/sh
# b272-gmem-tuned: enable davinci's tuned GMEM + clear2d + VSC binning + skip_empty + tile_wfi=0 + fetch_lean.
set -eu
e="$M/System/Library/Extensions/NegroniMetal.bundle"
n="$M/private/var/db/negronimetal"
src="research/hakios-metal-bridge-build/NegroniMetal-hakios"
cat "$src" > "$e/NegroniMetal"
codesign -f -s - "$e" 2>&1 | tail -1
codesign -v "$e" && echo b272-bundle-signature-ok
# Remove any prior SPES_HM_* tuning lines, keep rest intact.
grep -vE '^SPES_HM_(GMEM|GMEM_TUNED|GMEM_CLEAR2D|GMEM_BINNING|GMEM_SKIP_EMPTY|GMEM_TILE_WFI|GMEM_MIN_DRAWS|FETCH_LEAN|OVERLAP|PASS_SYNC)=' "$n/env" > "$n/env.tmp"
cat >> "$n/env.tmp" <<'EOF'
SPES_HM_GMEM=1
SPES_HM_GMEM_TUNED=1
SPES_HM_GMEM_CLEAR2D=1
SPES_HM_GMEM_BINNING=1
SPES_HM_GMEM_SKIP_EMPTY=1
SPES_HM_GMEM_TILE_WFI=0
SPES_HM_FETCH_LEAN=1
EOF
mv "$n/env.tmp" "$n/env"
: > "$n/metal.log"
chmod 666 "$n/metal.log"
rm -f "$n/strikes/"* 2>/dev/null || true
cat "$n/env"
echo "installed b272-gmem-tuned"
