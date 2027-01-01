#!/bin/sh
# b96-gd-filldbg: create writable metal.log so telemetry & fill flush diagnostics are recorded
n="$M/private/var/db/negronimetal"
: > "$n/metal.log"
chmod 666 "$n/metal.log"
touch "$n/telemetry"
printf 'TU_DEBUG=noconform,sysmem\n' > "$n/env"
cat "$n/env"
