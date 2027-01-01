#!/bin/sh
# b108-home-fast-f16: pure Home Screen/Library on all74.img (spesgpucensus=0)
# with m2v/0013 native FP16 on Turnip WITHOUT NoContraction or Fma(x,y,-0.0)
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
p="$M/System/Library/xpc/launchd.plist"
python3 -I - "$p" <<'PY'
import plistlib, sys
d = plistlib.load(open(sys.argv[1], 'rb'))
k = '/System/Library/LaunchDaemons/dev.spes.appopen.plist'
if k in d['LaunchDaemons']:
    del d['LaunchDaemons'][k]
    print('removed', k)
plistlib.dump(d, open(sys.argv[1], 'wb'), fmt=plistlib.FMT_BINARY)
PY
