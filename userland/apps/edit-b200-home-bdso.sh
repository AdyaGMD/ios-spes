#!/bin/sh
# b200-home-bdso: test SPES_BDSO_MODE=1 on deterministic Home Screen (all84-phase0.img)
# to measure GPU ms saved and visual diff for PBGRAXm_TimgBdsoA2Xhfn_Isrc (222.7 Mpx)
# and PBGRAXm_TcimBdsoA2Xhf_Ialp (239.0 Mpx).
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
printf 'TU_DEBUG=noconform,sysmem\nTU_SPES_FB_FLUSH=2\nSPES_FAST_CLEAR=1\nSPES_METAL_WORK=1\nSPES_NO_REPLAY=1\nSPES_BG_CACHE=1\nSPES_BVCM_MODE=1\nSPES_BAR_CACHE=1\nSPES_BAR_FUSE=1\nSPES_PROF_CB=1\nSPES_BDSO_MODE=1\n' > "$n/env"
echo "installed b200-home-bdso (SPES_BDSO_MODE=1)"
