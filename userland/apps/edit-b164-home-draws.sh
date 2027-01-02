#!/bin/sh
# b164-home-draws: capture SPES_METAL_DRAWS on Home Screen / App Library (bar ON, m2v/0024+0025+0026).
set -eu
n="$M/private/var/db/negronimetal"
rm -f "$n/home-draws.txt"
: > "$n/home-draws.txt"
chmod 666 "$n/home-draws.txt"
: > "$n/metal.log"
chmod 666 "$n/metal.log"
touch "$n/telemetry"
printf 'TU_DEBUG=noconform,sysmem\nSPES_FAST_CLEAR=1\nSPES_METAL_WORK=1\nSPES_NO_REPLAY=1\nSPES_METAL_DRAWS=/var/db/negronimetal/home-draws.txt\n' > "$n/env"
echo "enabled SPES_METAL_DRAWS -> /var/db/negronimetal/home-draws.txt"
