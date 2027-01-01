#!/bin/sh
# b85-ubwc-gmem: UBWC ON + force GMEM via 0003 TU_SPES_TUNE cost model
n="$M/private/var/db/negronimetal"
printf 'TU_DEBUG=noconform\nTU_SPES_TUNE=100000,100000,100000,100000,100000,100000,0,0,0,0,0,0,0,0\n' > "$n/env"
cat "$n/env"
rm -f "$M/private/var/tmp/spesvideo.txt"
