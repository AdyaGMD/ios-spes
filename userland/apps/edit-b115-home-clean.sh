#!/bin/sh
# b115-home-clean: pure Home Screen / Library / Switcher baseline on all75.img (kernel 0199)
# Clean b112b NegroniMetal (m2v/0001..0012,0014 + frontend/0001..0015, m2v/0013 reverted)
n="$M/private/var/db/negronimetal"
: > "$n/metal.log"
chmod 666 "$n/metal.log"
touch "$n/telemetry"
printf 'TU_DEBUG=noconform,sysmem\nSPES_FAST_BAR=1\nSPES_METAL_WORK=1\n' > "$n/env"
cat "$n/env"
# Remove GeometryJump auto-open so spesauto tests pure Home Screen / Library / Switcher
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
