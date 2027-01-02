#!/bin/sh
# b171-home-check-env: 1-variable test restoring telemetry + SPES_METAL_WORK=1 on exact b170 binaries.
set -eu
n="$M/private/var/db/negronimetal"
: > "$n/metal.log"
chmod 666 "$n/metal.log"
touch "$n/telemetry"
printf 'TU_DEBUG=noconform,sysmem\nTU_SPES_FB_FLUSH=2\nSPES_FAST_CLEAR=1\nSPES_METAL_WORK=1\nSPES_NO_REPLAY=1\n' > "$n/env"
echo "restored telemetry + SPES_METAL_WORK=1 (same b170 binaries)"
