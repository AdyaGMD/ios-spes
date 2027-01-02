#!/bin/sh
# b152-insta-vs: TEMPORARY launch job to open Instagram for vertical-only scroll profiling (spesvs=1).
# Remove this LaunchDaemon entry from /System/Library/xpc/launchd.plist once Instagram profiling finishes!
set -eu
pl="$M/System/Library/LaunchDaemons/dev.spes.appopen.plist"
tmp="$(mktemp)"
python3 - "$pl" "$tmp" <<'PY'
import plistlib, sys
dst = sys.argv[2]
d = {
    "Label": "dev.spes.appopen",
    "ProgramArguments": ["/redwood/bin/spesrun", "85", "/redwood/bin/spesapp", "open", "com.burbn.instagram"],
    "RunAtLoad": True,
    "KeepAlive": False,
}
open(dst, "wb").write(plistlib.dumps(d, fmt=plistlib.FMT_BINARY))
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
echo "installed temporary dev.spes.appopen for com.burbn.instagram (remove after profiling)"
