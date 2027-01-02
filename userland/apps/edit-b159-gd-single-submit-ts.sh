#!/bin/sh
# b159-gd-single-submit-ts: install NegroniMetal with m2v/0024 + fixed m2v/0025 (1 CB / 1 VkSubmitInfo with timestamps).
# Bar ON (no SPES_FAST_BAR), keeps dev.spes.wifi watch daemon, keeps temporary GD bench launch at t=70s.
set -eu
e="$M/System/Library/Extensions/NegroniMetal.bundle"
n="$M/private/var/db/negronimetal"
g="research/metal-build-c0a451f/stage/System/Library/Extensions/NegroniMetal.bundle"
cat "$g/NegroniMetal" > "$e/NegroniMetal"
codesign -f -s - "$e" 2>&1 | tail -1
codesign -v "$e" && echo metal-bundle-signature-ok
: > "$n/metal.log"
chmod 666 "$n/metal.log"
touch "$n/telemetry"
printf 'TU_DEBUG=noconform,sysmem\nSPES_FAST_CLEAR=1\nSPES_METAL_WORK=1\nSPES_NO_REPLAY=1\n' > "$n/env"
echo "installed m2v/0024 + fixed m2v/0025 (single CB + timestamps)"
