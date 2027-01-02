#!/bin/sh
# Build libhakios_metal_bridge.a + NegroniMetal-hakios (opt-in alternate backend for spes).
set -eu
ROOT="/Users/adya/Documents/iosspes"
SDK="/Applications/Xcode.app/Contents/Developer/Platforms/iPhoneOS.platform/Developer/SDKs/iPhoneOS27.2.sdk"
HM="$ROOT/research/davinci-metal/components/metal/plugin"
MESA_SRC="$ROOT/research/davinci-mesa/mesa-25.0.7"
MESA_BUILD="$ROOT/research/davinci-mesa/build-arm64"
FLAME="$ROOT/research/metal-build-c0a451f/src/flame/phone/metal2"
PLUGIN="$ROOT/research/metal-build-c0a451f/src/metal/plugin"
OUT="$ROOT/research/hakios-metal-bridge-build"
mkdir -p "$OUT"

CXX="xcrun clang++ -arch arm64 -isysroot $SDK -miphoneos-version-min=16.0"

echo "==> 1) Rebuilding libhakios-metal.a (with kRedwoodUserptr 0x49)..."
make -C "$HM" -j8 out/ios/libhakios-metal.a CHIP=610 MESA=1 SDK="$SDK" \
  IOS_CXX="$CXX" IOS_AR="ar rcs" \
  IOS_MESA_ROOT="$ROOT/research/davinci-mesa" IOS_MESA_SRC="$MESA_SRC" IOS_MESA_BUILD="$MESA_BUILD"

echo "==> 2) Compiling hakios_nmb_adapter.cpp..."
$CXX -std=c++17 -O2 -Wall -Wextra -Wno-unused-parameter -DHAKIOS_METAL_A610=1 -DHAKIOS_METAL_MESA \
  -I"$HM/include" -I"$HM/src" -I"$FLAME/bridge" \
  -isystem "$MESA_SRC/src" -isystem "$MESA_SRC/include" \
  -c "$ROOT/userland/hakios-metal-bridge/hakios_nmb_adapter.cpp" \
  -o "$OUT/hakios_nmb_adapter.o"

echo "==> 3) Compiling NegroniMetal.mm + NativeBridgeMetalFrontend.mm..."
$CXX -std=c++17 -O2 -fobjc-arc -Wall -Wno-deprecated-declarations -Wno-unused-function \
  -DNMTL_CLASS=NegroniMTLDevice -I"$FLAME" \
  -c "$PLUGIN/NegroniMetal.mm" -o "$OUT/NegroniMetal.mm.o"
$CXX -std=c++17 -O2 -fobjc-arc -Wall -Wno-deprecated-declarations -Wno-unused-function \
  -DNMTL_CLASS=NegroniMTLDevice -I"$FLAME" \
  -c "$FLAME/NativeBridgeMetalFrontend.mm" -o "$OUT/NativeBridgeMetalFrontend.mm.o"

echo "==> 4) Linking NegroniMetal-hakios bundle..."
MESA_LIBS="$MESA_BUILD/src/compiler/air/libair.a \
$MESA_BUILD/src/freedreno/ir3/libfreedreno_ir3.a \
$MESA_BUILD/src/freedreno/isa/libir3encode.a \
$MESA_BUILD/src/freedreno/isa/libir3decode.a \
$MESA_BUILD/src/compiler/isaspec/libisaspec.a \
$MESA_BUILD/src/compiler/nir/libnir.a \
$MESA_BUILD/src/compiler/libcompiler.a \
$MESA_BUILD/src/freedreno/fdl/libfreedreno_layout.a \
$MESA_BUILD/src/freedreno/common/libfreedreno_common.a \
$MESA_BUILD/src/util/libmesa_util.a \
$MESA_BUILD/src/util/libmesa_util_sse41.a \
$MESA_BUILD/src/util/blake3/libblake3.a \
$MESA_BUILD/src/c11/impl/libmesa_util_c11.a"

$CXX -bundle -Wl,-dead_strip -o "$OUT/NegroniMetal-hakios" \
  "$OUT/NegroniMetal.mm.o" "$OUT/NativeBridgeMetalFrontend.mm.o" "$OUT/hakios_nmb_adapter.o" \
  "$HM/out/ios/libhakios-metal.a" $MESA_LIBS \
  -lz -lm -lc++ \
  -framework Foundation -framework Metal -framework IOSurface -framework IOKit -framework CoreFoundation

codesign -f -s - "$OUT/NegroniMetal-hakios"
ls -lh "$OUT/NegroniMetal-hakios"
echo "==> DONE: $OUT/NegroniMetal-hakios"
