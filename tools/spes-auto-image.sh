#!/bin/bash
# Build an unattended test image: the current daily-driver boot arguments + spesauto (kernel patch 0171).
#   spes-auto-image.sh KERNEL NAME [SECS=240] [T0=110] [MORE_ARGS...]   -> shim/out/spes-ios-graphics-NAME.img
# SPES_SCALE=2 in the environment: iOS draws 750x1624 instead of 1125x2436.
# Never touches the phone. Refuses a boot line that XNU's 608-byte field would cut short.
set -euo pipefail
[[ $# -ge 2 ]] || { sed -n 2,5p "$0" >&2; exit 2; }
cd "$(dirname "$0")/.."
kernel=$1 name=$2 secs=${3:-240} t0=${4:-110}; shift $(( $# < 4 ? $# : 4 ))
export MKBOOTIMG=${MKBOOTIMG:-$PWD/tools/mkbootimg} CROSS_COMPILE=${CROSS_COMPILE:-aarch64-elf-} SPES_GPU_MHZ=${SPES_GPU_MHZ:-785}
[[ ${SPES_SCALE:-3} == 2 ]] && set -- "$@" spesscale=2      # both halves: device tree (mkadt.py) and kernel (0180)
auto="spesauto=$secs spesautot0=$t0"
[[ $secs == 0 ]] && auto=
export SWEET_EXTRA_ARGS="modem=1 wifi=1 adsp=1 sweetpanel=1 spesamp=2 spescodec=4 sweetfb_rate=0 spesmetal=1 spesddr_khz=2133000 spesgpu_cache=1${auto:+ $auto}${*:+ $*}"
tools/build-spes-ios-graphics.sh "$kernel" dtb/spes-live.dtb
out=shim/out/spes-ios-graphics-$name.img
last=$(echo "$SWEET_EXTRA_ARGS" | awk '{print $NF}')
python3 -I - shim/out/spes-ios-graphics.img "$last" <<'PY'
import re, sys
line = re.search(rb'debug=0xc serial=3[^\0]*', open(sys.argv[1], 'rb').read()).group().decode()
print('boot line:', len(line), 'of 607 bytes')
if len(line) >= 607 or 'wlan_mac=' not in line or sys.argv[2] not in line.split():
    sys.exit('refusing: the boot line was cut short')
PY
mv shim/out/spes-ios-graphics.img "$out"; shasum -a 256 "$out"
