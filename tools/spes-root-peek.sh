#!/bin/bash
# Read files of the phone's iOS root without changing it (phone in OrangeFox): spes-root-peek.sh OUTDIR PATH...
set -euo pipefail
[[ $# -ge 2 ]] || { sed -n 2p "$0" >&2; exit 2; }
cd "$(dirname "$0")/.."; out=$1; shift; mkdir -p "$out"; cur=research/spes-root-current.img; look=research/spes-root-look.img
python3 tools/spes-root-sync.py pull "$cur" | tail -1; rm -f "$look"; cp -c "$cur" "$look"
dev=$(hdiutil attach -nomount -noverify -imagekey diskimage-class=CRawDiskImage "$look" | awk 'NR==1{print $1}')
fsck_hfs -fy "${dev/disk/rdisk}" >/dev/null 2>&1 || true; hdiutil detach "$dev" >/dev/null      # replays the clone's journal
M=$(mktemp -d /private/tmp/spespeek.XXXX); hdiutil attach -readonly -nobrowse -noverify -owners off -imagekey diskimage-class=CRawDiskImage -mountpoint "$M" "$look" >/dev/null
trap 'hdiutil detach "$M" >/dev/null 2>&1 || true; rmdir "$M"' EXIT
for p in "$@"; do if [[ -e $M/$p ]]; then cp -R "$M/$p" "$out/"; echo "read $p"; else echo "no $p"; fi; done
