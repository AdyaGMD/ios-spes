#!/bin/sh
# b191-insta-draws: capture SPES_METAL_DRAWS on live Instagram vertical scroll (spesvs=1)
# on top of the current b190 stack (SPES_BG_CACHE=1, SPES_BVCM_MODE=1, TU_SPES_FB_FLUSH=2).
# Temporary dev.spes.appopen.plist opens com.burbn.instagram; remove afterward.
set -eu
n="$M/private/var/db/negronimetal"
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
d = plistlib.loads(open(sys.argv[1], "rb").read())
d.setdefault("LaunchDaemons", {})["/System/Library/LaunchDaemons/dev.spes.appopen.plist"] = {
    "Label": "dev.spes.appopen",
    "ProgramArguments": ["/redwood/bin/spesrun", "85", "/redwood/bin/spesapp", "open", "com.burbn.instagram"],
    "RunAtLoad": True,
    "KeepAlive": False,
}
open(sys.argv[2], "wb").write(plistlib.dumps(d, fmt=plistlib.FMT_BINARY))
PY
cat "$tmp2" > "$lp"
rm -f "$tmp2"

rm -f "$n/insta-draws.txt"
: > "$n/insta-draws.txt"
chmod 666 "$n/insta-draws.txt"
: > "$n/metal.log"
chmod 666 "$n/metal.log"
touch "$n/telemetry"
printf 'TU_DEBUG=noconform,sysmem\nTU_SPES_FB_FLUSH=2\nSPES_FAST_CLEAR=1\nSPES_METAL_WORK=1\nSPES_NO_REPLAY=1\nSPES_BG_CACHE=1\nSPES_BVCM_MODE=1\nSPES_METAL_DRAWS=/var/db/negronimetal/insta-draws.txt\n' > "$n/env"
echo "installed b191-insta-draws (SPES_METAL_DRAWS -> insta-draws.txt)"
