#!/bin/sh
# b236-no-metal: disable Metal in backboardd (backup clients -> clients.b235) to isolate whether
# b235/b235b t=4.3s freeze is even caused by NegroniMetal-hakios / RedwoodGPU
set -eu
n="$M/private/var/db/negronimetal"
if [ -f "$n/clients" ]; then
  cp "$n/clients" "$n/clients.b235"
  : > "$n/clients"
  echo "backed up and emptied var/db/negronimetal/clients"
fi
e="$M/System/Library/Extensions/NegroniMetal.bundle"
if [ -f "$e/clients" ]; then
  cp "$e/clients" "$e/clients.b235"
  : > "$e/clients"
  echo "backed up and emptied bundle clients"
fi
if [ -f "$e/clients.local" ]; then
  cp "$e/clients.local" "$e/clients.local.b235"
  : > "$e/clients.local"
  echo "backed up and emptied bundle clients.local"
fi
codesign -f -s - "$e" 2>&1 | tail -1
codesign -v "$e" && echo b236-bundle-signature-ok
: > "$n/metal.log"
chmod 666 "$n/metal.log"
rm -f "$n/strikes/"* 2>/dev/null || true
echo "installed b236-no-metal"
