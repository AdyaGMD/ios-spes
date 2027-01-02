#!/bin/sh
# b207-hmprobe3: A610 live-compiled compute/texture/clear/render probe
set -eu
src="research/davinci-metal/components/metal/plugin/out/ios/hakios-metal-probe"
dst="$M/redwood/bin/hakios-metal-probe"
cat "$src" > "$dst"
chmod 755 "$dst"
codesign -f -s - "$dst" 2>&1 | tail -1
codesign -v "$dst" && echo hmprobe3-signature-ok

: > "$M/private/var/db/negronimetal/hmprobe.log"
: > "$M/private/var/db/negronimetal/hmprobe.out"
: > "$M/private/var/db/negronimetal/hmprobe.err"
chmod 666 "$M/private/var/db/negronimetal/hmprobe.log" "$M/private/var/db/negronimetal/hmprobe.out" "$M/private/var/db/negronimetal/hmprobe.err"
echo "installed b207-hmprobe3"
