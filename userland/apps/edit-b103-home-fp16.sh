#!/bin/sh
# b103-home-fp16: pure Home Screen/Library/Switcher on all74.img (spesgpucensus=0)
# with m2v/0013 native FP16 arithmetic/fma/conversion on Turnip (Adreno 610)
e="$M/System/Library/Extensions/NegroniMetal.bundle"
n="$M/private/var/db/negronimetal"
g="research/metal-build-c0a451f/stage/System/Library/Extensions/NegroniMetal.bundle"
cat "$g/NegroniMetal" > "$e/NegroniMetal"
codesign -f -s - "$e" 2>&1 | tail -1
codesign -v "$e" && echo bundle-signature-ok
: > "$n/metal.log"
chmod 666 "$n/metal.log"
touch "$n/telemetry"
printf 'TU_DEBUG=noconform,sysmem\n' > "$n/env"
cat "$n/env"
