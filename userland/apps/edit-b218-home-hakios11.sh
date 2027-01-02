#!/bin/sh
# b218-home-hakios11: revert b216 kAnswers rows (A/B check vs b216/b217 99KB hang) + save b217 metal.log
set -eu
e="$M/System/Library/Extensions/NegroniMetal.bundle"
n="$M/private/var/db/negronimetal"
mkdir -p research/loop/peek/peek-b217
cp "$n/metal.log" research/loop/peek/peek-b217/metal.log 2>/dev/null || true
src="research/hakios-metal-bridge-build/NegroniMetal-hakios"
cat "$src" > "$e/NegroniMetal"
codesign -f -s - "$e" 2>&1 | tail -1
codesign -v "$e" && echo hakios11-bundle-signature-ok
: > "$n/metal.log"
chmod 666 "$n/metal.log"
rm -f "$n/strikes/"* 2>/dev/null || true
echo "installed b218-home-hakios11"
