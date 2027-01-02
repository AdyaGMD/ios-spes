#!/bin/sh
# b276-clean: remove temporary dev.spes.appopen.plist after Stage 4/5 tests.
# Keeps verified hakios-metal stack (SPES_HM_GMEM=0, SPES_HM_FETCH_LEAN=1, real Home Indicator bar ON,
# full 1125x2436, dev.spes.wifi watch ON). NegroniMetal.m2v remains intact as instant fallback.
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
: > "$n/metal.log"
chmod 666 "$n/metal.log"
rm -f "$n/strikes/"* 2>/dev/null || true
cat "$n/env"
echo "removed temporary dev.spes.appopen.plist; clean boot to Home restored"
