#!/bin/sh
# b178-home-bgcache: test frontend/0024 (SPES_BG_CACHE=1) caching identical App Library blurred backdrop (ENC 7814..7819 -> pair[0]).
# Bar ON, full 1125x2436, dev.spes.wifi watch ON, no GD auto-launch.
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
printf 'TU_DEBUG=noconform,sysmem\nTU_SPES_FB_FLUSH=2\nSPES_FAST_CLEAR=1\nSPES_METAL_WORK=1\nSPES_NO_REPLAY=1\nSPES_BG_CACHE=1\n' > "$n/env"
echo "installed frontend/0024 SPES_BG_CACHE=1"
