#!/bin/sh
# b166-home-tulog: remove TU_SPES_UNORDERED (caused black streak on App Library glass),
# capture Turnip TU_SPES_DRAW_LOG + TU_SPES_TUNE_LOG for exact per-draw ALU/tex/fb_read/samples.
set -eu
n="$M/private/var/db/negronimetal"
rm -f "$n/tu-draws.txt" "$n/tu-tune.txt"
: > "$n/tu-draws.txt"
: > "$n/tu-tune.txt"
chmod 666 "$n/tu-draws.txt" "$n/tu-tune.txt"
: > "$n/metal.log"
chmod 666 "$n/metal.log"
touch "$n/telemetry"
printf 'TU_DEBUG=noconform,sysmem\nTU_SPES_DRAW_LOG=/var/db/negronimetal/tu-draws.txt\nTU_SPES_TUNE_LOG=/var/db/negronimetal/tu-tune.txt\nSPES_FAST_CLEAR=1\nSPES_METAL_WORK=1\nSPES_NO_REPLAY=1\n' > "$n/env"
echo "removed TU_SPES_UNORDERED; enabled TU_SPES_DRAW_LOG + TU_SPES_TUNE_LOG"
