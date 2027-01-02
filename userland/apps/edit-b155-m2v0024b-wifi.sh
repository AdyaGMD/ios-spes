#!/bin/sh
# b155-m2v0024b-wifi:
# 1. Install clean NegroniMetal with per-size m2v/0024 (3 per exact size, 128 MB cap; temp m2v/0025 removed).
# 2. Install /redwood/bin/speswifi and test `speswifi join` at t=65s (before Instagram opens at t=85s).
set -eu
e="$M/System/Library/Extensions/NegroniMetal.bundle"
n="$M/private/var/db/negronimetal"
g="research/metal-build-c0a451f/stage/System/Library/Extensions/NegroniMetal.bundle"
cat "$g/NegroniMetal" > "$e/NegroniMetal"
codesign -f -s - "$e" 2>&1 | tail -1
codesign -v "$e" && echo metal-bundle-signature-ok
: > "$n/metal.log"
rm -f "$n/memdiag.log"
chmod 666 "$n/metal.log"
touch "$n/telemetry"
printf 'TU_DEBUG=noconform,sysmem\nSPES_FAST_CLEAR=1\nSPES_METAL_WORK=1\nSPES_NO_REPLAY=1\n' > "$n/env"

mkdir -p "$M/redwood/bin"
cp research/speswifi "$M/redwood/bin/speswifi"
chmod 755 "$M/redwood/bin/speswifi"
rm -f "$M/private/var/tmp/speswifi.log"

pl="$M/System/Library/LaunchDaemons/dev.spes.wifitest.plist"
tmp="$(mktemp)"
python3 - "$tmp" <<'PY'
import plistlib, sys
d = {
    "Label": "dev.spes.wifitest",
    "ProgramArguments": ["/redwood/bin/spesrun", "65", "/redwood/bin/speswifi", "join"],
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
d.setdefault("LaunchDaemons", {})["/System/Library/LaunchDaemons/dev.spes.wifitest.plist"] = {
    "Label": "dev.spes.wifitest",
    "ProgramArguments": ["/redwood/bin/spesrun", "65", "/redwood/bin/speswifi", "join"],
    "RunAtLoad": True,
    "KeepAlive": False,
}
open(dst, "wb").write(plistlib.dumps(d, fmt=plistlib.FMT_BINARY))
PY
cat "$tmp2" > "$lp"
rm -f "$tmp2"
echo "installed clean m2v/0024 + /redwood/bin/speswifi join test"
