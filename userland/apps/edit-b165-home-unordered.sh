#!/bin/sh
# b165-home-unordered: measure exact cost of Turnip FLUSH_PER_OVERLAP_AND_OVERWRITE / sysmem_single_prim_mode
# on Home Screen / App Library (rp6, rp12) using already-compiled TU_SPES_UNORDERED=1.
set -eu
n="$M/private/var/db/negronimetal"
rm -f "$n/home-draws.txt"
: > "$n/metal.log"
chmod 666 "$n/metal.log"
touch "$n/telemetry"
printf 'TU_DEBUG=noconform,sysmem\nTU_SPES_UNORDERED=1\nSPES_FAST_CLEAR=1\nSPES_METAL_WORK=1\nSPES_NO_REPLAY=1\n' > "$n/env"
echo "enabled TU_SPES_UNORDERED=1 (measurement only)"
