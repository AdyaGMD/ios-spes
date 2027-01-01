#!/bin/sh
# b90-home-work: pure Home Screen/Library/Switcher run with SPES_METAL_WORK=1
# Also restores NegroniGL/env back to FD_MESA_DEBUG=gmem (42% faster than sysmem in GD)
g="$M/System/Library/Extensions/NegroniGL.bundle"
printf 'GeometryJump\n' > "$g/apps.local"
printf 'FD_MESA_DEBUG=gmem\n' > "$g/env"
chmod 644 "$g/env" "$g/apps.local"
n="$M/private/var/db/negronimetal"
printf 'TU_DEBUG=noconform,sysmem\nSPES_METAL_WORK=1\n' > "$n/env"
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
