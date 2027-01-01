#!/bin/sh
# b98-gd-rp7: print exact ENCs inside CB#1001..1005 during Geometry Dash
e="$M/System/Library/Extensions/NegroniMetal.bundle"
n="$M/private/var/db/negronimetal"
g="research/metal-build/stage/System/Library/Extensions/NegroniMetal.bundle"
cat "$g/NegroniMetal" > "$e/NegroniMetal"
codesign -f -s - "$e" 2>&1 | tail -1
codesign -v "$e" && echo bundle-signature-ok
: > "$n/metal.log"
chmod 666 "$n/metal.log"
touch "$n/telemetry"
printf 'TU_DEBUG=noconform,sysmem\nSPES_LOG_CB=1\n' > "$n/env"
cat "$n/env"
