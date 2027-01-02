#!/bin/sh
# b170-clean-final: clean zero-profiler production root with m2v/0024+0025+0026, Turnip 0009 (FB_FLUSH=2),
# authentic Home Indicator bar ON, full 1125x2436, dev.spes.wifi watch ON, no GD auto-launch.
set -eu
e="$M/System/Library/Extensions/NegroniMetal.bundle"
n="$M/private/var/db/negronimetal"
g="research/metal-build-c0a451f/stage/System/Library/Extensions/NegroniMetal.bundle"
cat "$g/NegroniMetal" > "$e/NegroniMetal"
cat research/turnip-build/libvulkan_freedreno.dylib > "$e/libvulkan_freedreno.dylib"
codesign -f -s - "$e/libvulkan_freedreno.dylib" 2>&1 | tail -1
codesign -f -s - "$e" 2>&1 | tail -1
codesign -v "$e" && echo metal-bundle-signature-ok
rm -f "$n/pass-gpu.txt" "$n/home-draws.txt" "$n/tu-draws.txt" "$n/tu-tune.txt" "$n/telemetry"
: > "$n/metal.log"
chmod 666 "$n/metal.log"
printf 'TU_DEBUG=noconform,sysmem\nTU_SPES_FB_FLUSH=2\nSPES_FAST_CLEAR=1\nSPES_NO_REPLAY=1\n' > "$n/env"
echo "installed clean production stack (m2v/0024+0025+0026 + Turnip 0009 FB_FLUSH=2, zero profilers)"
