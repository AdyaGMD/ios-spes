#!/bin/sh
# b111-home-fast-f16: pure Home Screen/Library on all75.img (kernel 0199)
# tests m2v/0013 fast FP16 + frontend/0012..0014 directly on Home Screen rp12 (matching b102-home-loaddc)
n="$M/private/var/db/negronimetal"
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
