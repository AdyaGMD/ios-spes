#!/bin/sh
# b152-wifi-ts-insta:
# 1. Fix future timestamps (addedAt/lastJoined in 1970-01-01 00:02..00:04 vs boot 00:01) and clear JOIN_EXTENDED_STATUS on known networks; restore mStageAutoJoin/optimizedAutoJoin defaults.
# 2. TEMPORARY launch job to open Instagram at 85s for safe vertical-only scroll profiling (spesvs=1).
set -eu
wf="$M/private/var/preferences/SystemConfiguration/com.apple.wifi.plist"
tmp="$(mktemp)"
python3 - "$wf" "$tmp" <<'PY'
import datetime, plistlib, sys
src, dst = sys.argv[1], sys.argv[2]
d = plistlib.loads(open(src, "rb").read())
d["mStageAutoJoin"] = True
d["optimizedAutoJoin"] = True
d["LoggingFileEnabled"] = True
d["LoggingFileClassC"] = True
past = datetime.datetime(1970, 1, 1, 0, 0, 10)
changed = 0
for n in d.get("List of known networks", []):
    if n.get("ALLOW_WPA2_PSK"):
        for k in ("addedAt", "lastJoined", "prevJoined", "lastUpdated"):
            n[k] = past
        n.pop("JOIN_EXTENDED_STATUS", None)
        n.pop("AutoJoinDisabled", None)
        n.pop("DisableUntilDate", None)
        changed += 1
open(dst, "wb").write(plistlib.dumps(d, fmt=plistlib.FMT_BINARY))
print(f"updated {changed} WPA2 known-network timestamp/status fields")
PY
cat "$tmp" > "$wf"
rm -f "$tmp"
rm -f "$M/private/var/logs/wifimanager.log"

pl="$M/System/Library/LaunchDaemons/dev.spes.appopen.plist"
tmp2="$(mktemp)"
python3 - "$tmp2" <<'PY'
import plistlib, sys
d = {
    "Label": "dev.spes.appopen",
    "ProgramArguments": ["/redwood/bin/spesrun", "85", "/redwood/bin/spesapp", "open", "com.burbn.instagram"],
    "RunAtLoad": True,
    "KeepAlive": False,
}
open(sys.argv[1], "wb").write(plistlib.dumps(d, fmt=plistlib.FMT_BINARY))
PY
cat "$tmp2" > "$pl"
rm -f "$tmp2"

lp="$M/System/Library/xpc/launchd.plist"
tmp3="$(mktemp)"
python3 - "$lp" "$tmp3" <<'PY'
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
cat "$tmp3" > "$lp"
rm -f "$tmp3"
echo "installed temporary dev.spes.appopen for com.burbn.instagram (vertical-only spesvs=1)"
