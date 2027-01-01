#!/bin/sh
# b112-gd-grace: Geometry Dash on all76.img (kernel 0200, spesgrace_us=10500)
# Clean NegroniMetal (m2v/0001..0012,0014 + frontend/0001..0014 + Turnip 0008, m2v/0013 reverted)
e="$M/System/Library/Extensions/NegroniMetal.bundle"
n="$M/private/var/db/negronimetal"
g="research/metal-build-c0a451f/stage/System/Library/Extensions/NegroniMetal.bundle"
cat "$g/NegroniMetal" > "$e/NegroniMetal"
codesign -f -s - "$e" 2>&1 | tail -1
codesign -v "$e" && echo metal-bundle-signature-ok
: > "$n/metal.log"
chmod 666 "$n/metal.log"
touch "$n/telemetry"
printf 'TU_DEBUG=noconform,sysmem\nSPES_FAST_BAR=1\n' > "$n/env"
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
