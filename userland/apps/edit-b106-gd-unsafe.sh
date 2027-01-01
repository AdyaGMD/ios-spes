#!/bin/sh
# b106-gd-unsafe: Geometry Dash on all74.img (spesgpucensus=0) with SPES_FAST_BAR=1 + NEGRONIMETAL_POLICY=unsafe
n="$M/private/var/db/negronimetal"
: > "$n/metal.log"
chmod 666 "$n/metal.log"
touch "$n/telemetry"
printf 'TU_DEBUG=noconform,sysmem\nNEGRONIMETAL_POLICY=unsafe\nSPES_FAST_BAR=1\n' > "$n/env"
cat "$n/env"
g="$M/System/Library/Extensions/NegroniGL.bundle"
printf 'GeometryJump\n' > "$g/apps.local"
printf 'FD_MESA_DEBUG=gmem\n' > "$g/env"
chmod 644 "$g/env" "$g/apps.local"
p="$M/System/Library/xpc/launchd.plist"
t=$(mktemp)
python3 tools/add-launchd-job.py "$p" "$t" dev.spes.appopen /redwood/bin/spesrun 70 /redwood/bin/spesapp open com.robtop.geometryjump
cat "$t" > "$p"
rm -f "$t"
