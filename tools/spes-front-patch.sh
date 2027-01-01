#!/bin/bash
# Regenerates frontend/0005 from the working front end; run before every Metal build.
cd /Users/adya/Documents/iosspes; S=$(mktemp -d); M=research/metal-build/src/flame/phone/metal2/NativeBridgeMetalFrontend.mm; P=userland/metal-patches/frontend/0005-spes-compressed-twins.patch
{ head -1 $P; echo; diff -u research/front-before-twins.mm $M | sed -e "1s|.*|--- a/flame/phone/metal2/NativeBridgeMetalFrontend.mm|" -e "2s|.*|+++ b/flame/phone/metal2/NativeBridgeMetalFrontend.mm|"; } > $S/p5; cp $S/p5 $P
