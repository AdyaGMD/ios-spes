#!/bin/sh
# b102-home-loaddc: pure Home Screen/Library/Switcher on all74.img (spesgpucensus=0)
# with m2v/0012 (loadskip) + frontend/0012 (fills held/hidden), no dev.spes.appopen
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
