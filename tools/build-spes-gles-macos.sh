#!/bin/bash
# Build OpenGL ES for applications on spes's A610: iOSPlus10's negronigl (Mesa 25.0.7 freedreno behind
# Apple's EAGL, CAEAGLLayer drawables included) as NegroniGL.bundle. Never touches the phone.
#   tree:  Mesa 25.0.7 + HackiOS b4c5513 tools/mesa patches + iOSPlus10's negronigl and Darwin patches
#          + the spes bank layout (chip 0x06010001: highest_bank_bit 14, as our Turnip).
#   out:   research/gles-build/NegroniGL.bundle, ngl_test (ad-hoc signed)
# The kernel names the bundle to libGFXShared (patch 0173); the bundle's apps.local says which programs
# get contexts (install-time file: "* -backboardd").
set -euo pipefail
[[ $# == 3 ]] || { echo 'usage: build-spes-gles-macos.sh HACKIOS_USERLAND IOSPLUS10 IOS_SDK' >&2; exit 2; }
hack=$(cd "$1" && pwd); ip10=$(cd "$2" && pwd); sdk=$(cd "$3" && pwd)
root=$(cd "$(dirname "$0")/.." && pwd); ngl="$ip10/userland/negronigl"
b="$root/research/gles-build"; tar="$root/research/mesa-build/mesa-25.0.7.tar.xz"
hc=b4c5513e2df93689895d21fd3b93b723a7bcfdd3; ic=1910109
[[ $(git -C "$ip10" rev-parse --short=7 HEAD) == "$ic" ]] || { echo "iOSPlus10 not at $ic" >&2; exit 1; }
printf '%s\n' "592272df3cf01e85e7db300c449df5061092574d099da275d19e97ef0510f8a6  $tar" | shasum -a 256 -c - >/dev/null
mkdir -p "$b"; src="$b/mesa-25.0.7"
if [[ ! -f "$src/.spes-gles" ]]; then
  [[ ! -d "$src" ]] || { echo "partial tree $src: inspect, then remove it" >&2; exit 1; }
  tar -xJf "$tar" -C "$b"
  for p in freedreno-darwin ir3-round-default ir3-shift-split ir3-ssbo-subdword; do
    git -C "$hack" show "$hc:tools/mesa/$p.patch" | patch -s --no-backup-if-mismatch -d "$src" -p1
  done
  for p in "$ngl"/mesa-patches/*.patch "$ip10/userland/turnip/mesa-patches/0001-turnip-darwin.patch"; do
    patch -s --no-backup-if-mismatch -d "$src" -p1 < "$p"
  done
  mkdir -p "$src/src/redwood-drm"
  echo 'typedef int negronigl_redwood_drm_placeholder;' > "$src/src/redwood-drm/redwood_drm.c"
  python3 - "$src/src/freedreno/common/freedreno_dev_info.c" <<'PY'
import sys
from pathlib import Path
p=Path(sys.argv[1]);s=p.read_text()
a="      modified = *orig;"
b=a+"\n      /* SPES: match the kernel's SM6225 bank layout. */\n      if (id->chip_id == 0x06010001) modified.highest_bank_bit = 14;"
assert s.count(a)==1
p.write_text(s.replace(a,b))
PY
  find "$src" -name '*.orig' -delete
  touch "$src/.spes-gles"
fi
for p in "$root"/userland/gles-patches/mesa/*.patch; do      # Mesa itself, once each
  if patch -p1 -R --dry-run -s -f -d "$src" < "$p" >/dev/null 2>&1; then continue; fi
  patch -s -p1 --batch --no-backup-if-mismatch -d "$src" < "$p"; echo "mesa: spes $(basename "$p")"
done
t="$src/src/gallium/targets/negronigl"; mkdir -p "$t"
rsync -a --checksum --delete --exclude mesa-patches --exclude '*.md' "$ngl/" "$t/"
for p in "$root"/userland/gles-patches/*.patch; do patch -s -p1 --batch --no-backup-if-mismatch -d "$t" < "$p"; echo "negronigl: spes $(basename "$p")"; done
for f in xf86drm.h negroni_drm.c negroni_drm.h ngl_abi.h; do cp "$t/drm/$f" "$src/src/redwood-drm/"; done
cp "$ngl/log.c" "$src/src/redwood-drm/log.c"
sed -i '' -e 's/FD730/FD610/g' -e 's/freedreno A730/freedreno A610/' \
  -e 's/setenv("FD_MESA_DEBUG", "sysmem", 0)/setenv("FD_MESA_DEBUG", "sysmem,noubwc", 0)/' "$t/negronigl.c"   # as xnu/graphics/spes_gl_preflight.c
grep -q 'strstr(renderer, "FD610")' "$t/negronigl.c"; grep -q '"sysmem,noubwc", 0' "$t/negronigl.c"
# our display path waits for a surface's GPU fence (SweetFramebuffer.cpp, SweetSurfaceDrawn), so a present need not
# glFinish: the game's next frame overlaps the GPU's work on this one. Files/env that ask glFinish still win.
python3 - "$t/view.c" <<'PY'
import sys
p=sys.argv[1]; s=open(p).read()
a='*why = "the kernel has no RedwoodWaitsForGPU (older than 0289): the IOSurface lock does not wait for the GPU";\n\t\treturn 1;'
b='*why = "spes: the display waits for the GPU fence, the IOSurface lock does not";\n\t\treturn 0;'
if b not in s:
    assert s.count(a)==1; open(p,'w').write(s.replace(a,b))
PY
# BUNDLE/env: KEY=VALUE lines set before anything of ours reads them (sandboxed applications can read the bundle), so
# FD_MESA_DEBUG and the like are tuned on the phone without a new build.
if ! grep -q spes_bundle_env "$t/view.c"; then cat >> "$t/view.c" <<'C'

__attribute__((constructor)) static void
spes_bundle_env(void)
{
	char path[600], line[256];
	bundle_file(path, sizeof(path), "env");
	FILE *f = path[0] != 0 ? fopen(path, "r") : NULL;
	while (f != NULL && fgets(line, sizeof(line), f) != NULL) {
		line[strcspn(line, "\r\n")] = 0;
		char *eq = strchr(line, '=');
		if (line[0] != '#' && eq != NULL && eq != line) {
			*eq = 0;
			setenv(line, eq + 1, 1);
			ngl_log("negronigl: env %s=%s", line, eq + 1);
		}
	}
	if (f != NULL) {
		fclose(f);
	}
}
C
fi
export PATH="$root/research/mesa-build/venv/bin:/opt/homebrew/opt/bison/bin:$PATH"
cat > "$b/cross.ini" <<INI
[binaries]
c = ['/usr/bin/clang', '-target', 'arm64-apple-ios16.0', '-mcpu=cortex-a53', '-isysroot', '$sdk']
cpp = ['/usr/bin/clang++', '-target', 'arm64-apple-ios16.0', '-mcpu=cortex-a53', '-isysroot', '$sdk', '-fuse-cxa-atexit']
objc = ['/usr/bin/clang', '-target', 'arm64-apple-ios16.0', '-mcpu=cortex-a53', '-isysroot', '$sdk']
ar = '/usr/bin/ar'
strip = '/usr/bin/strip'
nm = '/usr/bin/nm'
pkg-config = 'false'
[built-in options]
c_args = ['-Wno-error=incompatible-function-pointer-types']
c_link_args = ['-Wl,-ios_version_min,16.0']
cpp_link_args = ['-Wl,-ios_version_min,16.0']
[host_machine]
system = 'darwin'
subsystem = 'ios'
cpu_family = 'aarch64'
cpu = 'arm64'
endian = 'little'
[properties]
needs_exe_wrapper = true
INI
[[ -f "$b/build/build.ninja" ]] || meson setup "$b/build" "$src" --cross-file "$b/cross.ini" --wrap-mode=nofallback \
  --buildtype=release -Db_ndebug=true -Ddefault_library=static \
  -Dplatforms= -Degl=disabled -Dglx=disabled -Dgbm=disabled -Dglvnd=disabled -Dosmesa=false \
  -Dgallium-drivers=freedreno,softpipe -Dfreedreno-kmds=msm -Dvulkan-drivers= -Dllvm=disabled \
  -Dshared-glapi=enabled -Dgles1=disabled -Dgles2=enabled -Dopengl=true \
  -Dzstd=disabled -Dexpat=disabled -Dxmlconfig=disabled -Dshader-cache=disabled \
  -Dvalgrind=disabled -Dlibunwind=disabled -Dlmsensors=disabled -Dbuild-tests=false \
  -Dperfetto=false -Dgallium-va=disabled -Dgallium-vdpau=disabled -Dgallium-xa=disabled \
  -Dgallium-rusticl=false -Dteflon=false -Dvideo-codecs= -Dtools= -Dhtml-docs=disabled
g=src/gallium/targets/negronigl
ninja -C "$b/build" -j"$(sysctl -n hw.ncpu)" $g/ngl_test $g/NegroniGL.bin
out="$b/NegroniGL.bundle"; rm -rf "$out"; mkdir -p "$out"
cp "$b/build/$g/NegroniGL.bin" "$out/NegroniGL"; cp "$ngl/plugin/Info.plist" "$out/Info.plist"; cp "$b/build/$g/ngl_test" "$b/ngl_test"
syms=$(nm -gU "$out/NegroniGL" | awk '{print $3}' | sed 's/^_//')
while read -r n; do grep -qx "$n" <<<"$syms" || { echo "NegroniGL: $n not exported" >&2; exit 1; }; done < <(
  grep -v '^#' "$ngl/plugin/gld-names.txt" | grep .
  printf '%s\n' gldInitializeLibrary gldTerminateLibrary gliTerminateLibrary gliCreateContext gliBindViewES gliPresentViewES)
! nm -m "$out/NegroniGL" | grep -q dyld_stub_binder || { echo 'NegroniGL: imports dyld_stub_binder' >&2; exit 1; }
codesign --force --sign - "$b/ngl_test"; codesign --force --sign - "$out"; codesign -v "$out"
lipo -archs "$out/NegroniGL" | grep -qx arm64
shasum -a 256 "$out/NegroniGL" "$b/ngl_test"
echo "Built OpenGL ES for applications; nothing installed on the phone."
