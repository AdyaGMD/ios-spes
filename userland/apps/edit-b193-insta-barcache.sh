#!/bin/sh
# b193-insta-barcache: frontend/0026 SPES_BAR_CACHE=1 (refresh portrait Home Indicator bar
# blur/luma chain once every 15 frames while keeping the real bar drawn every frame).
# Removes SPES_FAST_BAR=1 diagnostic. Keeps dev.spes.appopen.plist for Instagram vscroll test.
set -eu
e="$M/System/Library/Extensions/NegroniMetal.bundle"
n="$M/private/var/db/negronimetal"
g="research/metal-build-c0a451f/stage/System/Library/Extensions/NegroniMetal.bundle"
cat "$g/NegroniMetal" > "$e/NegroniMetal"
codesign -f -s - "$e" 2>&1 | tail -1
codesign -v "$e" && echo metal-bundle-signature-ok
touch "$n/telemetry"
: > "$n/metal.log"
chmod 666 "$n/metal.log"
printf 'TU_DEBUG=noconform,sysmem\nTU_SPES_FB_FLUSH=2\nSPES_FAST_CLEAR=1\nSPES_METAL_WORK=1\nSPES_NO_REPLAY=1\nSPES_BG_CACHE=1\nSPES_BVCM_MODE=1\nSPES_BAR_CACHE=1\n' > "$n/env"
echo "installed b193-insta-barcache (NegroniMetal 7fce9a67, SPES_BAR_CACHE=1)"
