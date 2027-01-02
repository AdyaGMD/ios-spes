#!/bin/sh
# b146-wifi-diag: set Enable5GhzAutoJoinScan=True and turn WiFiPolicy log level to Debug
set -eu
f="$M/private/var/preferences/SystemConfiguration/com.apple.wifi.plist"
tmp="$(mktemp)"
python3 - "$f" "$tmp" <<'PY'
import plistlib, sys
src, dst = sys.argv[1], sys.argv[2]
d = plistlib.loads(open(src, "rb").read())
d["Enable5GhzAutoJoinScan"] = True
d["LoggingFileEnabled"] = True
d["LoggingFileClassC"] = True
open(dst, "wb").write(plistlib.dumps(d, fmt=plistlib.FMT_BINARY))
PY
cat "$tmp" > "$f"
rm -f "$tmp"

wp="$M/private/var/preferences/Logging/Subsystems/com.apple.WiFiPolicy.plist"
if [ -f "$wp" ]; then
  tmp2="$(mktemp)"
  python3 - "$wp" "$tmp2" <<'PY'
import plistlib, sys
src, dst = sys.argv[1], sys.argv[2]
d = plistlib.loads(open(src, "rb").read())
d.setdefault("DEFAULT-OPTIONS", {}).setdefault("Level", {})["Enable"] = "Debug"
d["DEFAULT-OPTIONS"]["Level"]["Persist"] = "Debug"
open(dst, "wb").write(plistlib.dumps(d, fmt=plistlib.FMT_BINARY))
PY
  cat "$tmp2" > "$wp"
  rm -f "$tmp2"
fi
echo "updated com.apple.wifi.plist (Enable5GhzAutoJoinScan=True) and WiFiPolicy log level"
