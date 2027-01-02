#!/bin/sh
# b205b-hmprobe: launch hakios-metal-probe directly via /redwood/bin/spesrun (no /bin/sh)
# with binary plist format matching dev.spes.appopen.plist.
set -eu
src="research/davinci-metal/components/metal/plugin/out/ios/hakios-metal-probe"
dst="$M/redwood/bin/hakios-metal-probe"
cat "$src" > "$dst"
chmod 755 "$dst"
codesign -f -s - "$dst" 2>&1 | tail -1
codesign -v "$dst" && echo hmprobe-signature-ok
rm -f "$M/redwood/bin/run-hmprobe.sh"

pl="$M/System/Library/LaunchDaemons/dev.spes.hmprobe.plist"
lp="$M/System/Library/xpc/launchd.plist"
tmp="$(mktemp)"
python3 - "$pl" "$lp" "$tmp" <<'PY'
import plistlib, sys
pl_path, lp_path, tmp_path = sys.argv[1:]
entry = {
    "Label": "dev.spes.hmprobe",
    "ProgramArguments": ["/redwood/bin/spesrun", "45", "/redwood/bin/hakios-metal-probe"],
    "RunAtLoad": True,
    "KeepAlive": False,
    "EnvironmentVariables": {"HMPROBE_LOG": "/private/var/db/negronimetal/hmprobe.log"},
    "StandardOutPath": "/private/var/db/negronimetal/hmprobe.out",
    "StandardErrorPath": "/private/var/db/negronimetal/hmprobe.err",
}
open(pl_path, "wb").write(plistlib.dumps(entry, fmt=plistlib.FMT_BINARY))
d = plistlib.loads(open(lp_path, "rb").read())
d.setdefault("LaunchDaemons", {})["/System/Library/LaunchDaemons/dev.spes.hmprobe.plist"] = entry
open(tmp_path, "wb").write(plistlib.dumps(d, fmt=plistlib.FMT_BINARY))
PY
cat "$tmp" > "$lp"
rm -f "$tmp"
: > "$M/private/var/db/negronimetal/hmprobe.log"
: > "$M/private/var/db/negronimetal/hmprobe.out"
: > "$M/private/var/db/negronimetal/hmprobe.err"
chmod 666 "$M/private/var/db/negronimetal/hmprobe.log" "$M/private/var/db/negronimetal/hmprobe.out" "$M/private/var/db/negronimetal/hmprobe.err"
echo "installed b205b-hmprobe (spesrun 45)"
