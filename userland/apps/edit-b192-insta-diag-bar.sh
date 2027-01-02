#!/bin/sh
# b192-insta-diag-bar: TEMPORARY 1-variable diagnostic (SPES_FAST_BAR=1, NO SPES_METAL_DRAWS)
# to measure whether Instagram's 29-33 fps cap is caused by the 5 Home Indicator bar passes
# (68% of ENCs in b191) or by Instagram's own CPU/VideoToolbox frame pacing.
# Do NOT keep SPES_FAST_BAR=1 — real Home Indicator bar must stay ON for final builds!
set -eu
n="$M/private/var/db/negronimetal"
: > "$n/metal.log"
chmod 666 "$n/metal.log"
touch "$n/telemetry"
printf 'TU_DEBUG=noconform,sysmem\nTU_SPES_FB_FLUSH=2\nSPES_FAST_CLEAR=1\nSPES_METAL_WORK=1\nSPES_NO_REPLAY=1\nSPES_BG_CACHE=1\nSPES_BVCM_MODE=1\nSPES_FAST_BAR=1\n' > "$n/env"
echo "installed temporary b192-insta-diag-bar (SPES_FAST_BAR=1 diagnostic only)"
