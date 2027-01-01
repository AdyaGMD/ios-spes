#!/bin/sh
# b93-gd-work: capture backboardd Metal passes/draws during Geometry Dash on all73.img (kernel 0198)
n="$M/private/var/db/negronimetal"
rm -f "$n/gd-draws.txt" "$n/metal.log"
printf 'TU_DEBUG=noconform,sysmem\nSPES_METAL_WORK=1\nSPES_METAL_DRAWS=/var/db/negronimetal/gd-draws.txt\n' > "$n/env"
cat "$n/env"
g="$M/System/Library/Extensions/NegroniGL.bundle"
printf 'GeometryJump\n' > "$g/apps.local"
printf 'FD_MESA_DEBUG=gmem\n' > "$g/env"
chmod 644 "$g/env" "$g/apps.local"
