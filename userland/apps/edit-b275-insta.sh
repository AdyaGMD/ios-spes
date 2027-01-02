#!/bin/sh
# b275-insta: Stage 5 Instagram (two-plane YCbCr8_420_2P video + vertical feed scroll) on hakios-metal.
# Temporary dev.spes.appopen.plist ONLY for this run; removed right after in b276-clean.
set -eu
n="$M/private/var/db/negronimetal"
: > "$n/metal.log"
chmod 666 "$n/metal.log"
rm -f "$n/strikes/"* 2>/dev/null || true

pl="$M/System/Library/LaunchDaemons/dev.spes.appopen.plist"
tmp="$(mktemp)"
python3 - "$tmp" <<'PY'
import plistlib, sys
d = {
    "Label": "dev.spes.appopen",
    "ProgramArguments": ["/redwood/bin/spesrun", "85", "/redwood/bin/spesapp", "open", "com.burbn.instagram"],
    "RunAtLoad": True,
    "KeepAlive": False,
}
open(sys.argv[1], "wb").write(plistlib.dumps(d, fmt=plistlib.FMT_BINARY))
PY
cat "$tmp" > "$pl"
rm -f "$tmp"

lp="$M/System/Library/xpc/launchd.plist"
tmp2="$(mktemp)"
python3 - "$lp" "$tmp2" <<'PY'
import plistlib, sys
src, dst = sys.argv[1], sys.argv[2]
d = plistlib.loads(open(src, "rb").read())
d.setdefault("LaunchDaemons", {})["/System/Library/LaunchDaemons/dev.spes.appopen.plist"] = {
    "Label": "dev.spes.appopen",
    "ProgramArguments": ["/redwood/bin/spesrun", "85", "/redwood/bin/spesapp", "open", "com.burbn.instagram"],
    "RunAtLoad": True,
    "KeepAlive": False,
}
open(dst, "wb").write(plistlib.dumps(d, fmt=plistlib.FMT_BINARY))
PY
cat "$tmp2" > "$lp"
rm -f "$tmp2"
echo "enabled temporary Instagram Stage 5 test on hakios-metal"
