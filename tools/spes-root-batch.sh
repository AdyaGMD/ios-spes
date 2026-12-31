#!/bin/bash
# One root batch, start to finish: bring the local copy up to date, change a clone, install the changed
# blocks. The phone must be in OrangeFox. Usage:
#   spes-root-batch.sh NAME EDIT.sh [--write | --rehearse]
# EDIT.sh is sourced with M = the mounted clone; without --write the phone is only checked,
# with --rehearse it is not needed at all.
set -euo pipefail
[[ $# -ge 2 ]] || { echo 'usage: spes-root-batch.sh NAME EDIT.sh [--write]' >&2; exit 2; }
cd "$(dirname "$0")/.."; name=$1; edit=$2; write=${3:-}
cur=research/spes-root-current.img; new=research/spes-root-$name.img; d=research/spes-$name
[[ -f $cur ]] || { echo "no $cur: clone the last full copy to it first" >&2; exit 1; }
[[ ! -e $d && ! -e $new ]] || { echo "$d or $new exists" >&2; exit 1; }
fs() { local dev; dev=$(hdiutil attach -nomount -noverify -imagekey diskimage-class=CRawDiskImage "$1" | awk 'NR==1{print $1}')
  local rc=0; fsck_hfs "$2" "${dev/disk/rdisk}" > "$3" 2>&1 || rc=$?; hdiutil detach "$dev" >/dev/null; return $rc; }
[[ $write == --rehearse ]] || python3 tools/spes-root-sync.py pull "$cur"
cp -c "$cur" "$new"
fs "$new" -fy research/batch-fsck.log || { tail -5 research/batch-fsck.log; exit 1; }     # replays the journal of a clone only
M=$(mktemp -d /private/tmp/spesroot.XXXX)
hdiutil attach -readwrite -nobrowse -noverify -owners off -imagekey diskimage-class=CRawDiskImage -mountpoint "$M" "$new" >/dev/null
trap 'hdiutil detach "$M" >/dev/null 2>&1 || true' EXIT
[[ -d $M/System/Library/xpc && -d $M/redwood ]] || { echo 'not our iOS root' >&2; exit 1; }
( source "$edit" )     # a subshell: its variables are its own
df -m "$M" | tail -1; sync
hdiutil detach "$M" >/dev/null; trap - EXIT; rmdir "$M"
fs "$new" -fn research/batch-fsck.log || { echo 'the changed root does not pass fsck' >&2; tail -5 research/batch-fsck.log; exit 1; }
if [[ $write == --rehearse ]]; then rm "$new"; echo 'rehearsal passed; phone not touched, clone removed'; exit 0; fi
python3 tools/spes-root-sync.py install "$cur" "$new" "$d" $write
if [[ $write == --write ]]; then mv "$new" "$cur"; echo "installed; $cur is the phone's root, rollback: tools/spes-root-sync.py rollback $d --write"; fi
