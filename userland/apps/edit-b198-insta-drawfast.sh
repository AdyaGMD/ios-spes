#!/bin/sh
# b198-insta-drawfast: m2v/0027 draw CPU fast path (single sampler_maps call/draw,
# skip empty own/sort, heap_sets::bind empty-writes fast path, UnorderedWrites coalescing)
# with native timing (zero Instant::now() inside draw_resident) + SPES_PROF_CB=1.
set -eu
e="$M/System/Library/Extensions/NegroniMetal.bundle"
n="$M/private/var/db/negronimetal"
g="research/metal-build-c0a451f/stage/System/Library/Extensions/NegroniMetal.bundle"
cat "$g/NegroniMetal" > "$e/NegroniMetal"
codesign -f -s - "$e" 2>&1 | tail -1
codesign -v "$e" && echo metal-bundle-signature-ok
touch "$n/telemetry"
: > "$n/metal.log"
chmod 666 "$n/metal.log"
printf 'TU_DEBUG=noconform,sysmem\nTU_SPES_FB_FLUSH=2\nSPES_FAST_CLEAR=1\nSPES_METAL_WORK=1\nSPES_NO_REPLAY=1\nSPES_BG_CACHE=1\nSPES_BVCM_MODE=1\nSPES_BAR_CACHE=1\nSPES_BAR_FUSE=1\nSPES_PROF_CB=1\n' > "$n/env"
echo "installed b198-insta-drawfast (m2v/0027)"
