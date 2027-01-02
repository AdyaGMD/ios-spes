#!/bin/sh
# b177-final-no-gd: remove temporary dev.spes.appopen.plist, keep final verified winning stack:
# m2v/0024+0025+0026 + Turnip 0009 (TU_SPES_FB_FLUSH=2) + SPES_FAST_CLEAR=1 + SPES_NO_REPLAY=1
# + telemetry + SPES_METAL_WORK=1 (required for 217-231 f/5s Home/Library double-buffer speed),
# authentic Home Indicator bar ON, full 1125x2436, dev.spes.wifi watch ON.
set -eu
n="$M/private/var/db/negronimetal"
rm -f "$M/System/Library/LaunchDaemons/dev.spes.appopen.plist"
lp="$M/System/Library/xpc/launchd.plist"
tmp="$(mktemp)"
python3 - "$lp" "$tmp" <<'PY'
import plistlib, sys
src, dst = sys.argv[1], sys.argv[2]
d = plistlib.loads(open(src, "rb").read())
d.get("LaunchDaemons", {}).pop("/System/Library/LaunchDaemons/dev.spes.appopen.plist", None)
open(dst, "wb").write(plistlib.dumps(d, fmt=plistlib.FMT_BINARY))
PY
cat "$tmp" > "$lp"
rm -f "$tmp"
touch "$n/telemetry"
: > "$n/metal.log"
chmod 666 "$n/metal.log"
printf 'TU_DEBUG=noconform,sysmem\nTU_SPES_FB_FLUSH=2\nSPES_FAST_CLEAR=1\nSPES_METAL_WORK=1\nSPES_NO_REPLAY=1\n' > "$n/env"
echo "removed temporary dev.spes.appopen.plist; final winning stack active"
