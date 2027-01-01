e="$M/System/Library/Extensions/NegroniMetal.bundle"; n="$M/private/var/db/negronimetal"; g=research/metal-build/stage/System/Library/Extensions/NegroniMetal.bundle
cat "$g/NegroniMetal" > "$e/NegroniMetal"
cat research/turnip-build/libvulkan_freedreno.dylib > "$e/libvulkan_freedreno.dylib"
codesign -f -s - "$e" 2>&1 | tail -1; codesign -v "$e" && echo bundle-signature-ok
printf 'TU_DEBUG=noconform\n' > "$n/env"; cat "$n/env"
n="$M/private/var/db/negronimetal"; b="$M/redwood/bin"; p="$M/System/Library/xpc/launchd.plist"
python3 -I - "$p" <<'PY'
import plistlib,sys
d=plistlib.load(open(sys.argv[1],'rb')); k=[x for x in d['LaunchDaemons'] if 'vkbench' in x or 'vtdecode' in x]
for x in k: del d['LaunchDaemons'][x]
plistlib.dump(d,open(sys.argv[1],'wb'),fmt=plistlib.FMT_BINARY); print('removed',k)
PY
g="$M/System/Library/Extensions/NegroniGL.bundle"
cp research/gles-build/NegroniGL.bundle/NegroniGL "$g/NegroniGL"; rm -rf "$g/_CodeSignature"; [ ! -d research/gles-build/NegroniGL.bundle/_CodeSignature ] || cp -R research/gles-build/NegroniGL.bundle/_CodeSignature "$g/"
printf 'GeometryJump\n' > "$g/apps.local"; printf 'FD_MESA_DEBUG=gmem\n' > "$g/env"; chmod 755 "$g/NegroniGL"; chmod 644 "$g/env"; cat "$g/env"

for x in SpesVideo Instagram; do rm -rf "$M/Applications/$x.app"; cp -R research/batch14/$x.app "$M/Applications/"; done; rm -f "$M/private/var/tmp/spesvideo.txt"
p="$M/System/Library/xpc/launchd.plist"; t=$(mktemp)
python3 tools/add-launchd-job.py "$p" "$t" dev.spes.videoreg /redwood/bin/spesrun 62 /redwood/bin/spesapp register /Applications/SpesVideo.app
python3 tools/add-launchd-job.py "$t" "$t.1" dev.spes.instareg /redwood/bin/spesrun 64 /redwood/bin/spesapp register /Applications/Instagram.app
python3 tools/add-launchd-job.py "$t.1" "$t.2" dev.spes.appopen /redwood/bin/spesrun 107 /redwood/bin/spesapp open com.burbn.instagram
cat "$t.2" > "$p"; rm -f "$t" "$t.1" "$t.2"
