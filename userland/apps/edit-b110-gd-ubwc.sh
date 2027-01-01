#!/bin/sh
# b110-gd-ubwc: Geometry Dash on all75.img (kernel 0199: spesgpucensus=0 default + 2436x1125 UBWC 12320768)
# Installs updated NegroniGL (0003 A610 14/7/0 + 0004 UBWC) and NegroniMetal (m2v/0013..0014 + frontend/0013 + Turnip 0008)
e="$M/System/Library/Extensions/NegroniMetal.bundle"
n="$M/private/var/db/negronimetal"
g="research/metal-build-c0a451f/stage/System/Library/Extensions/NegroniMetal.bundle"
cat "$g/NegroniMetal" > "$e/NegroniMetal"
cat "$g/libvulkan_freedreno.dylib" > "$e/libvulkan_freedreno.dylib"
codesign -f -s - "$e" 2>&1 | tail -1
codesign -v "$e" && echo metal-bundle-signature-ok
: > "$n/metal.log"
chmod 666 "$n/metal.log"
touch "$n/telemetry"
rm -rf "$n/cache"
printf 'TU_DEBUG=noconform,sysmem\nSPES_FAST_BAR=1\n' > "$n/env"
cat "$n/env"
gl="$M/System/Library/Extensions/NegroniGL.bundle"
cat "research/gles-build/NegroniGL.bundle/NegroniGL" > "$gl/NegroniGL"
codesign -f -s - "$gl" 2>&1 | tail -1
codesign -v "$gl" && echo gles-bundle-signature-ok
printf 'GeometryJump\n' > "$gl/apps.local"
printf 'FD_MESA_DEBUG=gmem\n' > "$gl/env"
chmod 644 "$gl/env" "$gl/apps.local"
p="$M/System/Library/xpc/launchd.plist"
t=$(mktemp)
python3 tools/add-launchd-job.py "$p" "$t" dev.spes.appopen /redwood/bin/spesrun 70 /redwood/bin/spesapp open com.robtop.geometryjump
cat "$t" > "$p"
rm -f "$t"
