#!/bin/sh
# b94-gd-fills: install NegroniMetal with frontend/0012 (keep held opaque fills across state updates)
# Clean measurement vs b92-gd-0198 on all73.img (kernel 0198)
e="$M/System/Library/Extensions/NegroniMetal.bundle"
n="$M/private/var/db/negronimetal"
g="research/metal-build/stage/System/Library/Extensions/NegroniMetal.bundle"
cat "$g/NegroniMetal" > "$e/NegroniMetal"
codesign -f -s - "$e" 2>&1 | tail -1
codesign -v "$e" && echo bundle-signature-ok
rm -f "$n/gd-draws.txt" "$n/metal.log"
printf 'TU_DEBUG=noconform,sysmem\n' > "$n/env"
cat "$n/env"
gl="$M/System/Library/Extensions/NegroniGL.bundle"
printf 'GeometryJump\n' > "$gl/apps.local"
printf 'FD_MESA_DEBUG=gmem\n' > "$gl/env"
chmod 644 "$gl/env" "$gl/apps.local"
cat "$gl/env"
