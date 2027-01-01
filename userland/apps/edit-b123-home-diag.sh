#!/bin/sh
# b123-home-diag: Home Screen/Library diagnostic for c1skip misses and intermittent A2Xhf opaque=0
e="$M/System/Library/Extensions/NegroniMetal.bundle"
n="$M/private/var/db/negronimetal"
g="research/metal-build-c0a451f/stage/System/Library/Extensions/NegroniMetal.bundle"
cat "$g/NegroniMetal" > "$e/NegroniMetal"
codesign -f -s - "$e" 2>&1 | tail -1
codesign -v "$e" && echo metal-bundle-signature-ok
: > "$n/metal.log"
chmod 666 "$n/metal.log"
touch "$n/telemetry"
printf 'TU_DEBUG=noconform,sysmem\nSPES_FAST_BAR=1\nSPES_METAL_WORK=1\nSPES_FAST_CLEAR=1\n' > "$n/env"
cat "$n/env"
# Remove GeometryJump auto-open so spesauto tests pure Home Screen / Library
p="$M/System/Library/xpc/launchd.plist"
t=$(mktemp)
python3 - "$p" "$t" <<'PY'
import plistlib, sys
src, dst = sys.argv[1], sys.argv[2]
with open(src, 'rb') as f:
    pl = plistlib.load(f)
key = '/System/Library/LaunchDaemons/dev.spes.appopen.plist'
removed = pl.get('LaunchDaemons', {}).pop(key, None) is not None
print('removed-appopen-key:', removed)
with open(dst, 'wb') as f:
    plistlib.dump(pl, f, fmt=plistlib.FMT_BINARY)
PY
cat "$t" > "$p"
rm -f "$t"
echo removed-appopen
