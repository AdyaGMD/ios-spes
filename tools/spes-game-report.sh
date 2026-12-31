#!/bin/bash
# What a game did in a loop log: spes-game-report.sh LOG [PROCESS=GeometryJump]
f=$1 g=${2:-GeometryJump}; export LC_ALL=C
grep -a -E "\|$g\| negronigl: (env|flush|present)|exec $g|CRASH $g|backend stopped|not done with" "$f" | cut -c1-210 | head -20
l=$(grep -a -n "exec $g" "$f" | head -1 | cut -d: -f1); [[ -n $l ]] || { echo "$g never started"; exit 1; }
sed -n "$l,\$p" "$f" | grep -a -o "^RedwoodGPU: [0-9]* submissions in [0-9]* ms\|the GPU worked [0-9]* us on each of [0-9]*\|[0-9]* draws [0-9]* vertices\|[0-9]* clears [0-9]* px\|markers sysmem [0-9]* binning [0-9]* gmem [0-9]*\|SPES AUTO: phase end" |
  awk '/^RedwoodGPU/{s=$2;t=$5;next} /^the GPU/{printf "%5.1f submissions/s, %5.1f ms of GPU each (%d timed)  %s\n",s*1000/t,$4/1000,$9,x;x="";next} /phase end/{print;next} {x=x $0 "; "}'
