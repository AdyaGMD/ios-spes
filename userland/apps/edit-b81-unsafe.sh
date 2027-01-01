#!/bin/sh
# b81-unsafe: test NEGRONIMETAL_POLICY=unsafe (single variable change from b79)
n="$M/private/var/db/negronimetal"
printf 'TU_DEBUG=noconform,noubwc,sysmem\nNEGRONIMETAL_POLICY=unsafe\n' > "$n/env"
cat "$n/env"
rm -f "$M/private/var/tmp/spesvideo.txt"
