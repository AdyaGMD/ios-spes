#!/bin/sh
# b176-gd-verify: verify Turnip 0009 (TU_SPES_FB_FLUSH=2) + m2v/0024+0025+0026 + all84-phase0.img on GD (bar ON).
# Temporary dev.spes.appopen.plist ONLY for this benchmark; removed immediately after in b177-final-no-gd.
set -eu
n="$M/private/var/db/negronimetal"
: > "$n/metal.log"
chmod 666 "$n/metal.log"
touch "$n/telemetry"
printf 'TU_DEBUG=noconform,sysmem\nTU_SPES_FB_FLUSH=2\nSPES_FAST_CLEAR=1\nSPES_METAL_WORK=1\nSPES_NO_REPLAY=1\n' > "$n/env"

pl="$M/System/Library/LaunchDaemons/dev.spes.appopen.plist"
tmp="$(mktemp)"
python3 - "$tmp" <<'PY'
import plistlib, sys
d = {
    "Label": "dev.spes.appopen",
    "ProgramArguments": ["/redwood/bin/spesrun", "70", "/redwood/bin/spesapp", "open", "com.robtop.geometryjump"],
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
    "ProgramArguments": ["/redwood/bin/spesrun", "70", "/redwood/bin/spesapp", "open", "com.robtop.geometryjump"],
    "RunAtLoad": True,
    "KeepAlive": False,
}
open(dst, "wb").write(plistlib.dumps(d, fmt=plistlib.FMT_BINARY))
PY
cat "$tmp2" > "$lp"
rm -f "$tmp2"
echo "enabled temporary GD bench job (FB_FLUSH=2, bar ON)"
