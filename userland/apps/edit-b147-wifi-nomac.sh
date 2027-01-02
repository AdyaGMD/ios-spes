#!/bin/sh
# b147-wifi-nomac: test whether WiFiMacRandomizationSecureNetworks=False unblocks wifid auto-join sanitization
set -eu
f="$M/private/var/preferences/SystemConfiguration/com.apple.wifi.plist"
tmp="$(mktemp)"
python3 - "$f" "$tmp" <<'PY'
import plistlib, sys
src, dst = sys.argv[1], sys.argv[2]
d = plistlib.loads(open(src, "rb").read())
d["WiFiMacRandomizationSecureNetworks"] = False
d["WiFiMacRandomizationInternalUI"] = 0
d["LoggingFileEnabled"] = True
d["LoggingFileClassC"] = True
open(dst, "wb").write(plistlib.dumps(d, fmt=plistlib.FMT_BINARY))
PY
cat "$tmp" > "$f"
rm -f "$tmp"
echo "set WiFiMacRandomizationSecureNetworks=False"
