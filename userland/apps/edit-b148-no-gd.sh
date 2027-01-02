#!/bin/sh
# b148-no-gd: stop auto-launching Geometry Dash on boot, restore WiFiMacRandomizationSecureNetworks=True, keep wifid logging on for k0205 test
set -eu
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

wf="$M/private/var/preferences/SystemConfiguration/com.apple.wifi.plist"
tmp2="$(mktemp)"
python3 - "$wf" "$tmp2" <<'PY'
import plistlib, sys
src, dst = sys.argv[1], sys.argv[2]
d = plistlib.loads(open(src, "rb").read())
d["WiFiMacRandomizationSecureNetworks"] = True
d["WiFiMacRandomizationInternalUI"] = 1
d["Enable5GhzAutoJoinScan"] = True
d["LoggingFileEnabled"] = True
d["LoggingFileClassC"] = True
open(dst, "wb").write(plistlib.dumps(d, fmt=plistlib.FMT_BINARY))
PY
cat "$tmp2" > "$wf"
rm -f "$tmp2"
echo "removed dev.spes.appopen (GD auto-launch) and restored WiFiMacRandomizationSecureNetworks=True"
