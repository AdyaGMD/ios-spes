#!/bin/bash
# Compile-check kernel C and C++ files against the patched tree, no output: kcheck.sh XNU STUBS FILE...
# STUBS: a folder of empty generated headers (mach/*, DriverKit/*). For each file: its errors, 0 is a pass.
x=$1 s=$2; shift 2; d=()
for c in OSObject IOUserClient IOService IOMemoryMap IOMemoryDescriptor IOBufferMemoryDescriptor; do d+=("-D${c}_Methods=" "-D${c}_KernelMethods="); done
i=(); for p in . iokit iokit/Kernel/arm osfmk bsd libkern pexpert EXTERNAL_HEADERS security osfmk/libsa; do i+=("-I$x/$p"); done
rc=0
for f in "$@"; do
  if [[ $f == *.c ]]; then l=(-std=gnu11 -x c); else l=(-std=gnu++1z -x c++ -fapple-kext -fno-rtti); fi
  o=$(xcrun -sdk iphoneos clang -fsyntax-only "${l[@]}" -target arm64-apple-ios16.0 -mkernel -nostdinc -fno-exceptions \
    -mgeneral-regs-only -DSWEET -DARM64_BOARD_CONFIG_SWEET -DKERNEL -DKERNEL_PRIVATE -DXNU_KERNEL_PRIVATE -DPRIVATE -D__arm64__ -DARM64 -DAPPLE -DNeXT -DIOKITCPP \
    -DARM64_BOARD_CONFIG_BCM2837 "${d[@]}" -ferror-limit=0 "${i[@]}" "-I$s" "$f" 2>&1)
  n=$(grep -c ' error' <<<"$o"); echo "$n errors  $f"; grep ' error' <<<"$o" | cut -c1-240 | head -12; [[ $n == 0 ]] || rc=1
done
exit $rc
