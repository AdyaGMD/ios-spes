#!/bin/sh
# b87-nv12-2x2: install NegroniMetal with m2v/0011 (2x2 zero-branch NV12 4:2:0 kernel)
# Safe default compositor policy + TU_DEBUG=noconform,sysmem (best Home Screen & video config)
e="$M/System/Library/Extensions/NegroniMetal.bundle"
n="$M/private/var/db/negronimetal"
g="research/metal-build/stage/System/Library/Extensions/NegroniMetal.bundle"
cat "$g/NegroniMetal" > "$e/NegroniMetal"
codesign -f -s - "$e" 2>&1 | tail -1
codesign -v "$e" && echo bundle-signature-ok
printf 'TU_DEBUG=noconform,sysmem\n' > "$n/env"
cat "$n/env"
rm -f "$M/private/var/tmp/spesvideo.txt"
