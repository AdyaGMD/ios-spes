#!/bin/sh
# b95-gd-filldbg: install NegroniMetal with fill flush diagnostics + telemetry
e="$M/System/Library/Extensions/NegroniMetal.bundle"
n="$M/private/var/db/negronimetal"
g="research/metal-build/stage/System/Library/Extensions/NegroniMetal.bundle"
cat "$g/NegroniMetal" > "$e/NegroniMetal"
codesign -f -s - "$e" 2>&1 | tail -1
codesign -v "$e" && echo bundle-signature-ok
rm -f "$n/metal.log"
printf 'TU_DEBUG=noconform,sysmem\n' > "$n/env"
touch "$n/telemetry"
cat "$n/env"
