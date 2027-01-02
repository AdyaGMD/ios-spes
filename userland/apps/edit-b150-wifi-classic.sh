#!/bin/sh
# b150-wifi-classic: test mStageAutoJoin=False & optimizedAutoJoin=False (keep wifid file logging on)
set -eu
wf="$M/private/var/preferences/SystemConfiguration/com.apple.wifi.plist"
tmp="$(mktemp)"
python3 - "$wf" "$tmp" <<'PY'
import plistlib, sys
src, dst = sys.argv[1], sys.argv[2]
d = plistlib.loads(open(src, "rb").read())
d["mStageAutoJoin"] = False
d["optimizedAutoJoin"] = False
d["LoggingFileEnabled"] = True
d["LoggingFileClassC"] = True
open(dst, "wb").write(plistlib.dumps(d, fmt=plistlib.FMT_BINARY))
PY
cat "$tmp" > "$wf"
rm -f "$tmp"
# truncate wifimanager.log so b150 output is clean and easy to read
rm -f "$M/private/var/logs/wifimanager.log"
echo "set mStageAutoJoin=False optimizedAutoJoin=False and cleared wifimanager.log"
