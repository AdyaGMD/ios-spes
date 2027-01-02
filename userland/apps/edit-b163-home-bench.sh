#!/bin/sh
# b163-home-bench: remove temporary GD auto-launch (dev.spes.appopen.plist), keep dev.spes.wifi watch,
# keep NegroniMetal m2v/0024+0025+0026, bar ON, telemetry + work counts on for Home Screen measurement.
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
: > "$n/metal.log"
chmod 666 "$n/metal.log"
touch "$n/telemetry"
printf 'TU_DEBUG=noconform,sysmem\nSPES_FAST_CLEAR=1\nSPES_METAL_WORK=1\nSPES_NO_REPLAY=1\n' > "$n/env"
echo "removed temporary dev.spes.appopen.plist; ready for Home Screen benchmark"
