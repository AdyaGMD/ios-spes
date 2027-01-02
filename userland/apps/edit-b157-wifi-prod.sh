#!/bin/sh
# b157-wifi-prod:
# 1. Install production /redwood/bin/speswifi watch daemon (dev.spes.wifi.plist).
# 2. Remove temp dev.spes.wifitest.plist AND temp dev.spes.appopen.plist (no auto-launched GD or Instagram).
# 3. Revert Wi-Fi debug file logging (LoggingFileEnabled=False, LoggingFileClassC=False, delete wifimanager.log).
set -eu
cp research/speswifi "$M/redwood/bin/speswifi"
chmod 755 "$M/redwood/bin/speswifi"
rm -f "$M/private/var/tmp/speswifi.log" "$M/private/var/logs/wifimanager.log"

rm -f "$M/System/Library/LaunchDaemons/dev.spes.wifitest.plist"
rm -f "$M/System/Library/LaunchDaemons/dev.spes.appopen.plist"

pl="$M/System/Library/LaunchDaemons/dev.spes.wifi.plist"
tmp="$(mktemp)"
python3 - "$tmp" <<'PY'
import plistlib, sys
d = {
    "Label": "dev.spes.wifi",
    "ProgramArguments": ["/redwood/bin/speswifi", "watch"],
    "RunAtLoad": True,
    "KeepAlive": True,
    "ThrottleInterval": 10,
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
ld = d.setdefault("LaunchDaemons", {})
ld.pop("/System/Library/LaunchDaemons/dev.spes.wifitest.plist", None)
ld.pop("/System/Library/LaunchDaemons/dev.spes.appopen.plist", None)
ld["/System/Library/LaunchDaemons/dev.spes.wifi.plist"] = {
    "Label": "dev.spes.wifi",
    "ProgramArguments": ["/redwood/bin/speswifi", "watch"],
    "RunAtLoad": True,
    "KeepAlive": True,
    "ThrottleInterval": 10,
}
open(dst, "wb").write(plistlib.dumps(d, fmt=plistlib.FMT_BINARY))
PY
cat "$tmp2" > "$lp"
rm -f "$tmp2"

wf="$M/private/var/preferences/SystemConfiguration/com.apple.wifi.plist"
tmp3="$(mktemp)"
python3 - "$wf" "$tmp3" <<'PY'
import plistlib, sys
src, dst = sys.argv[1], sys.argv[2]
d = plistlib.loads(open(src, "rb").read())
d["LoggingFileEnabled"] = False
d["LoggingFileClassC"] = False
open(dst, "wb").write(plistlib.dumps(d, fmt=plistlib.FMT_BINARY))
PY
cat "$tmp3" > "$wf"
rm -f "$tmp3"

wp="$M/private/var/preferences/Logging/Subsystems/com.apple.WiFiPolicy.plist"
if [ -f "$wp" ]; then
  rm -f "$wp"
fi

echo "installed dev.spes.wifi watch daemon, removed temp jobs, restored quiet Wi-Fi logging"
