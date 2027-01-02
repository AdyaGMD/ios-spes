#!/bin/sh
# b145-wifi-diag: enable wifid file logging (LoggingFileEnabled=True, LoggingFileClassC=True) without touching networks
set -eu
f="$M/private/var/preferences/SystemConfiguration/com.apple.wifi.plist"
tmp="$(mktemp)"
python3 - "$f" "$tmp" <<'PY'
import plistlib, sys
src, dst = sys.argv[1], sys.argv[2]
d = plistlib.loads(open(src, "rb").read())
d["LoggingFileEnabled"] = True
d["LoggingFileClassC"] = True
open(dst, "wb").write(plistlib.dumps(d, fmt=plistlib.FMT_BINARY))
PY
cat "$tmp" > "$f"
rm -f "$tmp"
echo "enabled wifid file logging in com.apple.wifi.plist"
