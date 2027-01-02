#!/bin/sh
# b185-insta-scroll: TEMPORARY launch job to open Instagram for live vertical-only
# scroll profiling on the b182/b183/b184 stack (all84-vs-phase0.img, spesvs=1).
# Also records com.burbn.instagram notification authorizationStatus=1 (Denied,
# equivalent to tapping "Don't Allow") in BulletinBoard/VersionedSectionInfo.plist
# so the permission dialog does not block vertical scrolling.
# Remove dev.spes.appopen.plist afterward (b186-final-clean) so phone boots clean to Home.
set -eu
n="$M/private/var/db/negronimetal"

# Temporary Instagram auto-launch (same timing as b152/b155/b156).
pl="$M/System/Library/LaunchDaemons/dev.spes.appopen.plist"
tmp="$(mktemp)"
python3 - "$pl" "$tmp" <<'PY'
import plistlib, sys
d = {
    "Label": "dev.spes.appopen",
    "ProgramArguments": ["/redwood/bin/spesrun", "85", "/redwood/bin/spesapp", "open", "com.burbn.instagram"],
    "RunAtLoad": True,
    "KeepAlive": False,
}
open(sys.argv[2], "wb").write(plistlib.dumps(d, fmt=plistlib.FMT_BINARY))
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

# Pre-answer Instagram's notification prompt as Denied (1 = Don't Allow) in BulletinBoard.
vsi_path="$M/private/var/mobile/Library/BulletinBoard/VersionedSectionInfo.plist"
tmp3="$(mktemp)"
python3 - "$vsi_path" "$tmp3" <<'PY'
import plistlib, sys
vsi = plistlib.loads(open(sys.argv[1], "rb").read())
si = vsi.setdefault("sectionInfo", {})
if "com.burbn.instagram" not in si:
    tmpl = plistlib.loads(si["com.apple.mobileslideshow"])
    objs = tmpl["$objects"]
    objs[1]["sectionID"] = plistlib.UID(len(objs)); objs.append("com.burbn.instagram")
    objs[1]["displayName"] = plistlib.UID(len(objs)); objs.append("Instagram")
    objs[1]["appName"] = plistlib.UID(len(objs)); objs.append("Instagram")
    objs[1]["customSettingsBundle"] = plistlib.UID(0)
    objs[1]["customSettingsDetailControllerClass"] = plistlib.UID(0)
    objs[1]["isModificationAllowed"] = True
    objs[3]["authorizationStatus"] = 1
    objs[3]["lockScreenSetting"] = 1
    objs[3]["notificationCenterSetting"] = 1
    objs[3]["alertType"] = 0
    objs[3]["pushSettings"] = 0
    objs[3]["showsInLockScreen"] = False
    objs[3]["showsInNotificationCenter"] = False
    si["com.burbn.instagram"] = plistlib.dumps(tmpl, fmt=plistlib.FMT_BINARY)
    print("added com.burbn.instagram BBSectionInfo (authorizationStatus=1 Denied)")
else:
    d = plistlib.loads(si["com.burbn.instagram"])
    d["$objects"][3]["authorizationStatus"] = 1
    si["com.burbn.instagram"] = plistlib.dumps(d, fmt=plistlib.FMT_BINARY)
    print("updated com.burbn.instagram BBSectionInfo (authorizationStatus=1 Denied)")
open(sys.argv[2], "wb").write(plistlib.dumps(vsi, fmt=plistlib.FMT_BINARY))
PY
cat "$tmp3" > "$vsi_path"
rm -f "$tmp3"

# Also check env and clear metal.log for a clean Instagram-only capture.
touch "$n/telemetry"
: > "$n/metal.log"
chmod 666 "$n/metal.log"
printf 'TU_DEBUG=noconform,sysmem\nTU_SPES_FB_FLUSH=2\nSPES_FAST_CLEAR=1\nSPES_METAL_WORK=1\nSPES_NO_REPLAY=1\nSPES_BG_CACHE=1\n' > "$n/env"
echo "installed temporary dev.spes.appopen for com.burbn.instagram; metal.log cleared; env=$(tr '\n' ' ' < "$n/env")"
