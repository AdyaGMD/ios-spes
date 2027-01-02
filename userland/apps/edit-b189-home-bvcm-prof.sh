#!/bin/sh
# b189-home-bvcm-prof: TEMPORARY measurement probe (SPES_BVCM_MODE=1 skips App Library
# PBGRAXm_BvcmA2Xhf + PBGRAXm_TcimBvcmA2Xhf_Isup only) to measure exact GPU ms / fps cost.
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
printf 'TU_DEBUG=noconform,sysmem\nTU_SPES_FB_FLUSH=2\nSPES_FAST_CLEAR=1\nSPES_METAL_WORK=1\nSPES_NO_REPLAY=1\nSPES_BG_CACHE=1\nSPES_BVCM_MODE=1\n' > "$n/env"
echo "installed temporary SPES_BVCM_MODE=1 probe (NegroniMetal 15e34eec)"
