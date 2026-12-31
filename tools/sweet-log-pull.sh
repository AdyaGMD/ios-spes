#!/bin/sh
# Read the SWEET console log (kernel patch 0047) from a phone booted into
# OrangeFox recovery (fastboot boot recovery/recovery.img; adb root shell).
#   tools/sweet-log-pull.sh OUT.txt
# Only reads: the last 1025 blocks (4 KiB) of the userdata partition.
set -eu
out=${1:?usage: sweet-log-pull.sh OUT.txt}
dev=$(adb shell 'for d in /dev/block/by-name/userdata /dev/block/bootdevice/by-name/userdata; do [ -e $d ] && readlink -f $d && break; done' | tr -d '\r')
[ -n "$dev" ] || { echo "userdata block device not found" >&2; exit 1; }
bytes=$(adb shell blockdev --getsize64 "$dev" | tr -d '\r')
skip=$((bytes / 4096 - 1025))
adb exec-out "dd if=$dev bs=4096 skip=$skip count=1025 2>/dev/null" > "$out.bin"
size=$(python3 -c 'import os,sys; print(os.path.getsize(sys.argv[1]))' "$out.bin")
[ "$size" -eq 4198400 ] || { echo "Incomplete console log read: $size bytes" >&2; exit 1; }
echo "$dev: $bytes bytes, read blocks $skip.. ($size bytes)" >&2
python3 "$(dirname "$0")/sweet-log.py" "$out.bin" "$out"
# kernel patch 0187: what a boot that panicked or hung printed after its last write to the disk
adb shell 'mkdir -p /sys/fs/pstore; mount -t pstore pstore /sys/fs/pstore 2>/dev/null; cat /sys/fs/pstore/console-ramoops* 2>/dev/null' > "$out.ramoops" || true
if grep -a -q "SPES" "$out.ramoops"; then
  printf '\n===== end of the log as kept in memory (ramoops) =====\n' >> "$out"
  tail -c 60000 "$out.ramoops" >> "$out"
else
  rm -f "$out.ramoops"
fi
