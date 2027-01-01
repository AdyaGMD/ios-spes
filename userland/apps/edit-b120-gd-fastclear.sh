#!/bin/sh
# b120-gd-fastclear: Geometry Dash on all75.img + m2v/0015..0017 + frontend/0016..0017 (SPES_FAST_CLEAR=1)
n="$M/private/var/db/negronimetal"
: > "$n/metal.log"
chmod 666 "$n/metal.log"
touch "$n/telemetry"
printf 'TU_DEBUG=noconform,sysmem\nSPES_FAST_BAR=1\nSPES_FAST_CLEAR=1\nSPES_METAL_WORK=1\n' > "$n/env"
cat "$n/env"
gl="$M/System/Library/Extensions/NegroniGL.bundle"
printf 'GeometryJump\n' > "$gl/apps.local"
printf 'FD_MESA_DEBUG=gmem\n' > "$gl/env"
chmod 644 "$gl/env" "$gl/apps.local"
p="$M/System/Library/xpc/launchd.plist"
t=$(mktemp)
python3 tools/add-launchd-job.py "$p" "$t" dev.spes.appopen /redwood/bin/spesrun 70 /redwood/bin/spesapp open com.robtop.geometryjump
cat "$t" > "$p"
rm -f "$t"
