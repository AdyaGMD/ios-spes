#!/bin/sh
# b82-native-ycbcr: install NegroniMetal with m2v/0010-spes-native-ycbcr-sample.patch
# Clean single-variable test vs b80 (default compositor policy, no NEGRONIMETAL_POLICY=unsafe)
e="$M/System/Library/Extensions/NegroniMetal.bundle"
n="$M/private/var/db/negronimetal"
g="research/metal-build/stage/System/Library/Extensions/NegroniMetal.bundle"
cat "$g/NegroniMetal" > "$e/NegroniMetal"
codesign -f -s - "$e" 2>&1 | tail -1
codesign -v "$e" && echo bundle-signature-ok
printf 'TU_DEBUG=noconform,noubwc,sysmem\n' > "$n/env"
cat "$n/env"
rm -rf "$n/cache"
rm -f "$M/private/var/tmp/spesvideo.txt"
