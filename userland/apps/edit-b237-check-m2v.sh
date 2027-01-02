#!/bin/sh
# b237-check-m2v: restore clients and temporarily swap NegroniMetal.m2v in to verify
# the phone, kernel, and root are completely healthy after the b216-b235b freezes.
set -eu
e="$M/System/Library/Extensions/NegroniMetal.bundle"
n="$M/private/var/db/negronimetal"
if [ -f "$n/clients.b235" ]; then
  mv "$n/clients.b235" "$n/clients"
  echo "restored var/db/negronimetal/clients"
fi
if [ -f "$e/clients.b235" ]; then
  mv "$e/clients.b235" "$e/clients"
  echo "restored bundle clients"
fi
if [ -f "$e/clients.local.b235" ]; then
  mv "$e/clients.local.b235" "$e/clients.local"
  echo "restored bundle clients.local"
fi
cp "$e/NegroniMetal" "$e/NegroniMetal.hakios"
cp "$e/NegroniMetal.m2v" "$e/NegroniMetal"
codesign -f -s - "$e" 2>&1 | tail -1
codesign -v "$e" && echo b237-m2v-bundle-signature-ok
: > "$n/metal.log"
chmod 666 "$n/metal.log"
rm -f "$n/strikes/"* 2>/dev/null || true
echo "installed b237-check-m2v"
