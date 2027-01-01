#!/bin/sh
# b86-ubwc-unsafe: best baseline (b83 UBWC+sysmem) + NEGRONIMETAL_POLICY=unsafe
n="$M/private/var/db/negronimetal"
printf 'TU_DEBUG=noconform,sysmem\nNEGRONIMETAL_POLICY=unsafe\n' > "$n/env"
cat "$n/env"
rm -f "$M/private/var/tmp/spesvideo.txt"
