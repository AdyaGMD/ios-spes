#!/bin/sh
# b208-home-hakios: swap in opt-in NegroniMetal-hakios backend (sysmem default) for Home Screen test.
# Keeps NegroniMetal.m2v right beside it (and research/spes-b199-home-drawfast2 rollback intact).
set -eu
e="$M/System/Library/Extensions/NegroniMetal.bundle"
n="$M/private/var/db/negronimetal"
src="research/hakios-metal-bridge-build/NegroniMetal-hakios"
# Back up original m2v bundle binary once
if [ ! -f "$e/NegroniMetal.m2v" ]; then
    cp -p "$e/NegroniMetal" "$e/NegroniMetal.m2v"
fi
cat "$src" > "$e/NegroniMetal"
codesign -f -s - "$e" 2>&1 | tail -1
codesign -v "$e" && echo hakios-bundle-signature-ok

# Remove temporary hmprobe & appopen daemons so phone boots clean to Home Screen
rm -f "$M/System/Library/LaunchDaemons/dev.spes.hmprobe.plist"
rm -f "$M/System/Library/LaunchDaemons/dev.spes.appopen.plist"
lp="$M/System/Library/xpc/launchd.plist"
tmp="$(mktemp)"
python3 - "$lp" "$tmp" <<'PY'
import plistlib, sys
d = plistlib.loads(open(sys.argv[1], "rb").read())
ld = d.get("LaunchDaemons", {})
ld.pop("/System/Library/LaunchDaemons/dev.spes.hmprobe.plist", None)
ld.pop("/System/Library/LaunchDaemons/dev.spes.appopen.plist", None)
open(sys.argv[2], "wb").write(plistlib.dumps(d, fmt=plistlib.FMT_BINARY))
PY
cat "$tmp" > "$lp"
rm -f "$tmp"

# Writable stage cache for hakios-metal
mkdir -p "$n/hmcache"
chmod 777 "$n/hmcache"
touch "$n/telemetry"
: > "$n/metal.log"
chmod 666 "$n/metal.log"
rm -f "$n/strikes/"* 2>/dev/null || true

printf 'TU_DEBUG=noconform,sysmem\nTU_SPES_FB_FLUSH=2\nSPES_FAST_CLEAR=1\nSPES_METAL_WORK=1\nSPES_NO_REPLAY=1\nSPES_BG_CACHE=1\nSPES_BVCM_MODE=1\nSPES_BAR_CACHE=1\nSPES_BAR_FUSE=1\nSPES_PROF_CB=1\nSPES_HM_GMEM=0\nHAKIOS_METAL_CACHE=/private/var/db/negronimetal/hmcache\n' > "$n/env"
echo "installed b208-home-hakios (SPES_HM_GMEM=0 sysmem, m2v saved as NegroniMetal.m2v)"
