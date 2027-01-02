#!/bin/sh
# b167-home-fbflush1: install Turnip 0009 + test TU_SPES_FB_FLUSH=1 (NO_FLUSH + 1 CCU/UCHE flush per fb_read draw).
set -eu
e="$M/System/Library/Extensions/NegroniMetal.bundle"
n="$M/private/var/db/negronimetal"
cat research/turnip-build/libvulkan_freedreno.dylib > "$e/libvulkan_freedreno.dylib"
codesign -f -s - "$e/libvulkan_freedreno.dylib" 2>&1 | tail -1
codesign -f -s - "$e" 2>&1 | tail -1
codesign -v "$e" && echo metal-bundle-signature-ok
rm -f "$n/tu-draws.txt" "$n/tu-tune.txt"
: > "$n/metal.log"
chmod 666 "$n/metal.log"
touch "$n/telemetry"
printf 'TU_DEBUG=noconform,sysmem\nTU_SPES_FB_FLUSH=1\nSPES_FAST_CLEAR=1\nSPES_METAL_WORK=1\nSPES_NO_REPLAY=1\n' > "$n/env"
echo "installed Turnip 0009 + TU_SPES_FB_FLUSH=1"
