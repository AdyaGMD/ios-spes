#!/bin/sh
# b91-home-shadows: log which textures are shadowed in backboardd (SPES_METAL_SHADOWS)
n="$M/private/var/db/negronimetal"
rm -f "$n/shadows.txt"
printf 'TU_DEBUG=noconform,sysmem\nSPES_METAL_WORK=1\nSPES_METAL_SHADOWS=/var/db/negronimetal/shadows.txt\n' > "$n/env"
cat "$n/env"
