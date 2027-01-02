#!/bin/sh
# b199-home-drawfast2: clean boot to Home Screen with full b190+b194+b198+b199 stack
# (frontend/0024+0025+0026+0027+0028, m2v/0027+0028) + SPES_PROF_CB=1 for deterministic
# comparison against b190 (84.7% <16.67ms, rp12 16.32ms, rp13 16.38ms).
set -eu
e="$M/System/Library/Extensions/NegroniMetal.bundle"
n="$M/private/var/db/negronimetal"
g="research/metal-build-c0a451f/stage/System/Library/Extensions/NegroniMetal.bundle"
cat "$g/NegroniMetal" > "$e/NegroniMetal"
codesign -f -s - "$e" 2>&1 | tail -1
codesign -v "$e" && echo metal-bundle-signature-ok
# Temporarily remove Instagram auto-launch for deterministic Home Screen benchmark
rm -f "$M/System/Library/LaunchDaemons/dev.spes.appopen.plist"
lp="$M/System/Library/xpc/launchd.plist"
tmp="$(mktemp)"
python3 - "$lp" "$tmp" <<'PY'
import plistlib, sys
d = plistlib.loads(open(sys.argv[1], "rb").read())
d.get("LaunchDaemons", {}).pop("/System/Library/LaunchDaemons/dev.spes.appopen.plist", None)
open(sys.argv[2], "wb").write(plistlib.dumps(d, fmt=plistlib.FMT_BINARY))
PY
cat "$tmp" > "$lp"
rm -f "$tmp"
touch "$n/telemetry"
: > "$n/metal.log"
chmod 666 "$n/metal.log"
printf 'TU_DEBUG=noconform,sysmem\nTU_SPES_FB_FLUSH=2\nSPES_FAST_CLEAR=1\nSPES_METAL_WORK=1\nSPES_NO_REPLAY=1\nSPES_BG_CACHE=1\nSPES_BVCM_MODE=1\nSPES_BAR_CACHE=1\nSPES_BAR_FUSE=1\nSPES_PROF_CB=1\n' > "$n/env"
echo "installed b199-home-drawfast2 (m2v/0027+0028, Home Screen benchmark)"
