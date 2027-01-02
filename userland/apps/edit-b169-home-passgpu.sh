#!/bin/sh
# b169-home-passgpu: temporary SPES_PASS_GPU hardware timestamp capture on Home/Library (bar ON, FB_FLUSH=2).
set -eu
e="$M/System/Library/Extensions/NegroniMetal.bundle"
n="$M/private/var/db/negronimetal"
g="research/metal-build-c0a451f/stage/System/Library/Extensions/NegroniMetal.bundle"
cat "$g/NegroniMetal" > "$e/NegroniMetal"
codesign -f -s - "$e" 2>&1 | tail -1
codesign -v "$e" && echo metal-bundle-signature-ok
rm -f "$n/pass-gpu.txt"
: > "$n/pass-gpu.txt"
chmod 666 "$n/pass-gpu.txt"
: > "$n/metal.log"
chmod 666 "$n/metal.log"
touch "$n/telemetry"
printf 'TU_DEBUG=noconform,sysmem\nTU_SPES_FB_FLUSH=2\nSPES_PASS_GPU=/var/db/negronimetal/pass-gpu.txt\nSPES_FAST_CLEAR=1\nSPES_METAL_WORK=1\nSPES_NO_REPLAY=1\n' > "$n/env"
echo "installed temp SPES_PASS_GPU probe"
