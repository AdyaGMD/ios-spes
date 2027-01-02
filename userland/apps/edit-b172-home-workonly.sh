#!/bin/sh
# b172-home-workonly: 1-variable split of b170 vs b171 (SPES_METAL_WORK=1 ON, telemetry OFF).
set -eu
n="$M/private/var/db/negronimetal"
rm -f "$n/telemetry"
: > "$n/metal.log"
chmod 666 "$n/metal.log"
printf 'TU_DEBUG=noconform,sysmem\nTU_SPES_FB_FLUSH=2\nSPES_FAST_CLEAR=1\nSPES_METAL_WORK=1\nSPES_NO_REPLAY=1\n' > "$n/env"
echo "set SPES_METAL_WORK=1 ON, telemetry OFF"
