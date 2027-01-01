#!/bin/sh
# b104-home-no-round: Home Screen/Library/Switcher on all74.img (spesgpucensus=0)
# with m2v/0013 skip-half-round (keep fast f32 ops at ~4.7 ops/sp-cycle, zero f32<->f16 round trips)
e="$M/System/Library/Extensions/NegroniMetal.bundle"
n="$M/private/var/db/negronimetal"
g="research/metal-build-c0a451f/stage/System/Library/Extensions/NegroniMetal.bundle"
cat "$g/NegroniMetal" > "$e/NegroniMetal"
codesign -f -s - "$e" 2>&1 | tail -1
codesign -v "$e" && echo bundle-signature-ok
: > "$n/metal.log"
chmod 666 "$n/metal.log"
touch "$n/telemetry"
rm -rf "$n/cache"
printf 'TU_DEBUG=noconform,sysmem\n' > "$n/env"
cat "$n/env"
