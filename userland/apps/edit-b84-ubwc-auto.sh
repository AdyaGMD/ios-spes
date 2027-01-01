#!/bin/sh
# b84-ubwc-auto: UBWC ON + Turnip 0003 per-pass GMEM/sysmem autotune (remove noubwc and sysmem)
n="$M/private/var/db/negronimetal"
printf 'TU_DEBUG=noconform\n' > "$n/env"
cat "$n/env"
rm -f "$M/private/var/tmp/spesvideo.txt"
