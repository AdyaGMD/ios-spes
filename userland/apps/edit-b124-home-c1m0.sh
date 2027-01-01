#!/bin/sh
# b124-home-c1m0: test frontend/0019 skipping memoryless c1 clear on PBGRAXm_TimgA2S1Xhf_IsrcM0
e="$M/System/Library/Extensions/NegroniMetal.bundle"
n="$M/private/var/db/negronimetal"
g="research/metal-build-c0a451f/stage/System/Library/Extensions/NegroniMetal.bundle"
cat "$g/NegroniMetal" > "$e/NegroniMetal"
codesign -f -s - "$e" 2>&1 | tail -1
codesign -v "$e" && echo metal-bundle-signature-ok
: > "$n/metal.log"
chmod 666 "$n/metal.log"
touch "$n/telemetry"
printf 'TU_DEBUG=noconform,sysmem\nSPES_FAST_BAR=1\nSPES_METAL_WORK=1\nSPES_FAST_CLEAR=1\n' > "$n/env"
cat "$n/env"
