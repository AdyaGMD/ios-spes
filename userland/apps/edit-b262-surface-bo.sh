#!/bin/sh
# b262-surface-bo: import IOSurfaces via kRedwoodSurface (0x7e) using native_bridge_metal_set_surface_hook
# instead of kRedwoodUserptr (0x49), avoiding phystokv() panic on scanout slots!
set -eu
e="$M/System/Library/Extensions/NegroniMetal.bundle"
n="$M/private/var/db/negronimetal"
src="research/hakios-metal-bridge-build/NegroniMetal-hakios"
cat "$src" > "$e/NegroniMetal"
codesign -f -s - "$e" 2>&1 | tail -1
codesign -v "$e" && echo b262-bundle-signature-ok
: > "$n/metal.log"
: > "$n/hmtrace.log"
chmod 666 "$n/metal.log" "$n/hmtrace.log"
rm -f "$n/strikes/"* 2>/dev/null || true
echo "installed b262-surface-bo"
