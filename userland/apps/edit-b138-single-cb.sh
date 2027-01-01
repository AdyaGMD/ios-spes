#!/bin/sh
# b138-single-cb: GD WITH authentic Home Indicator swipe bar + m2v/0021 (single primary VkCommandBuffer per batch + inline barrier + SPES_NO_REPLAY=1)
e="$M/System/Library/Extensions/NegroniMetal.bundle"
n="$M/private/var/db/negronimetal"
g="research/metal-build-c0a451f/stage/System/Library/Extensions/NegroniMetal.bundle"
cat "$g/NegroniMetal" > "$e/NegroniMetal"
codesign -f -s - "$e" 2>&1 | tail -1
codesign -v "$e" && echo metal-bundle-signature-ok
: > "$n/metal.log"
: > "$n/m2vprof.log"
chmod 666 "$n/metal.log" "$n/m2vprof.log"
touch "$n/telemetry"
printf 'TU_DEBUG=noconform,sysmem\nSPES_FAST_CLEAR=1\nSPES_METAL_WORK=1\nSPES_NO_REPLAY=1\n' > "$n/env"
cat "$n/env"