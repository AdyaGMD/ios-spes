#!/bin/sh
# b168-home-fbflush2: test TU_SPES_FB_FLUSH=2 (hardware FLUSH_PER_OVERLAP instead of FLUSH_PER_OVERLAP_AND_OVERWRITE).
set -eu
n="$M/private/var/db/negronimetal"
: > "$n/metal.log"
chmod 666 "$n/metal.log"
touch "$n/telemetry"
printf 'TU_DEBUG=noconform,sysmem\nTU_SPES_FB_FLUSH=2\nSPES_FAST_CLEAR=1\nSPES_METAL_WORK=1\nSPES_NO_REPLAY=1\n' > "$n/env"
echo "set TU_SPES_FB_FLUSH=2"
