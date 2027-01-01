#!/bin/sh
# b92-gd-0198: test Geometry Dash (FD_MESA_DEBUG=gmem) on all73.img (kernel 0198 shared pushedOnce/pushedSeed)
n="$M/private/var/db/negronimetal"
rm -f "$n/shadows.txt"
printf 'TU_DEBUG=noconform,sysmem\n' > "$n/env"
cat "$n/env"
g="$M/System/Library/Extensions/NegroniGL.bundle"
printf 'GeometryJump\n' > "$g/apps.local"
printf 'FD_MESA_DEBUG=gmem\n' > "$g/env"
chmod 644 "$g/env" "$g/apps.local"
cat "$g/env"
p="$M/System/Library/xpc/launchd.plist"
t=$(mktemp)
python3 tools/add-launchd-job.py "$p" "$t" dev.spes.appopen /redwood/bin/spesrun 70 /redwood/bin/spesapp open com.robtop.geometryjump
cat "$t" > "$p"
rm -f "$t"
