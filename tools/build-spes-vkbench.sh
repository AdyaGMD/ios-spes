#!/bin/bash
# userland/vkbench -> research/vkbench/vkbench (arm64 iOS, ad-hoc signed). Needs glslc and Mesa's Vulkan headers.
set -e; cd "$(dirname "$0")/.."; o=research/vkbench; mkdir -p $o; : > $o/shaders.h
for s in quad.vert solid.frag tex.frag; do
  echo "static const uint32_t ${s/./_}[] =" >> $o/shaders.h; glslc -O --target-env=vulkan1.2 -mfmt=c userland/vkbench/$s -o - >> $o/shaders.h; echo ";" >> $o/shaders.h
done
clang -target arm64-apple-ios16.0 -mcpu=cortex-a53 -isysroot "$(xcrun --sdk iphoneos --show-sdk-path)" -O2 -Wall -Werror \
  -I$o -Iresearch/turnip-build/mesa-25.0.7/include userland/vkbench/vkbench.c -o $o/vkbench
codesign -f -s - $o/vkbench 2>&1; ls -l $o/vkbench
