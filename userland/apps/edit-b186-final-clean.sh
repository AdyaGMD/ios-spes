#!/bin/sh
# b186-final-clean: remove temporary dev.spes.appopen.plist after Instagram scroll verification.
# Keeps verified final stack: NegroniMetal 888d1258 (m2v/0024+0025+0026 + frontend/0024 v5 SPES_BG_CACHE=1),
# Turnip 0009 ddddf6f8 (TU_SPES_FB_FLUSH=2), SPES_FAST_CLEAR=1, SPES_NO_REPLAY=1,
# telemetry + SPES_METAL_WORK=1, authentic Home Indicator bar ON, full 1125x2436, dev.spes.wifi watch ON.
set -eu
n="$M/private/var/db/negronimetal"
rm -f "$M/System/Library/LaunchDaemons/dev.spes.appopen.plist"
lp="$M/System/Library/xpc/launchd.plist"
tmp="$(mktemp)"
python3 - "$lp" "$tmp" <<'PY'
import plistlib, sys
d = plistlib.loads(open(sys.argv[1], "rb").read())
d.get("LaunchDaemons", {}).pop("/System/Library/LaunchDaemons/dev.spes.appopen.plist", None)
open(sys.argv[2], "wb").write(plistlib.dumps(d, fmt=plistlib.FMT_BINARY))
PY
cat "$tmp" > "$lp"
rm -f "$tmp"
touch "$n/telemetry"
: > "$n/metal.log"
chmod 666 "$n/metal.log"
printf 'TU_DEBUG=noconform,sysmem\nTU_SPES_FB_FLUSH=2\nSPES_FAST_CLEAR=1\nSPES_METAL_WORK=1\nSPES_NO_REPLAY=1\nSPES_BG_CACHE=1\n' > "$n/env"
echo "removed temporary dev.spes.appopen.plist; clean boot to Home restored"
