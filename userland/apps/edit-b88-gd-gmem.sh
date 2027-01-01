#!/bin/sh
# b88-gd-gmem: launch Geometry Dash (com.robtop.geometryjump) on all72.img (0195+0197)
# Keep NegroniGL/env at FD_MESA_DEBUG=gmem and NegroniMetal/env at TU_DEBUG=noconform,sysmem
p="$M/System/Library/xpc/launchd.plist"
python3 -I - "$p" <<'PY'
import plistlib, sys
d = plistlib.load(open(sys.argv[1], 'rb'))
for k in sorted(d['LaunchDaemons']):
    if 'spes' in k.lower() or 'game' in k.lower() or 'gd' in k.lower() or 'geo' in k.lower():
        print(k, '->', d['LaunchDaemons'][k].get('ProgramArguments'))
PY
t=$(mktemp)
python3 tools/add-launchd-job.py "$p" "$t" dev.spes.appopen /redwood/bin/spesrun 70 /redwood/bin/spesapp open com.robtop.geometryjump
cat "$t" > "$p"
rm -f "$t"
g="$M/System/Library/Extensions/NegroniGL.bundle"
printf 'GeometryJump\n' > "$g/apps.local"
printf 'FD_MESA_DEBUG=gmem\n' > "$g/env"
chmod 644 "$g/env" "$g/apps.local"
cat "$g/env"
cat "$M/private/var/db/negronimetal/env"
