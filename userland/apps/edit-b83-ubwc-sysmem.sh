#!/bin/sh
# b83-ubwc-sysmem: enable UBWC in Turnip with sysmem (kernel all72 already has spesubwc=1)
n="$M/private/var/db/negronimetal"
printf 'TU_DEBUG=noconform,sysmem\n' > "$n/env"
cat "$n/env"
rm -f "$M/private/var/tmp/spesvideo.txt"
