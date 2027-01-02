#!/bin/sh
# b194-insta-barfuse: frontend/0027 SPES_BAR_FUSE=1 (keep 1125x2436 surface encoder open
# across skipped portrait Home Indicator bar passes so the post-bar pill/status pass reuses
# it, eliminating ~22 MB DDR store+load + extra render pass + barrier every skipped frame).
# Keeps dev.spes.appopen.plist for Instagram vscroll test.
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
printf 'TU_DEBUG=noconform,sysmem\nTU_SPES_FB_FLUSH=2\nSPES_FAST_CLEAR=1\nSPES_METAL_WORK=1\nSPES_NO_REPLAY=1\nSPES_BG_CACHE=1\nSPES_BVCM_MODE=1\nSPES_BAR_CACHE=1\nSPES_BAR_FUSE=1\n' > "$n/env"
echo "installed b194-insta-barfuse (SPES_BAR_CACHE=1 + SPES_BAR_FUSE=1)"
