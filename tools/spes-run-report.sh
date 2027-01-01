# spes-run-report.sh IMAGE : loop on it (root unchanged but for emptied logs), scrolling GPU times, bench, pictures
cd /Users/adya/Documents/iosspes; export LC_ALL=C; S=research/loop/peek; mkdir -p $S; n=$1
tools/spes-loop.py run shim/out/spes-ios-graphics-$n.img | tail -3; f=$(find research/loop -name "spes-ios-graphics-$n-*.txt" | sort | tail -1); echo "LOG $f"; tools/spes-shots.py $f research/loop/shots-$n.png | cut -c1-200
grep -a "RedwoodGPU: [0-9]* submissions in" $f | grep -o "^RedwoodGPU: [0-9]* submissions in [0-9]* ms\|GPU worked [0-9]* us" | paste - - | tail -13
grep -a "SPES PANIC\|SPES AUTO: watch\|in memory (ramoops\|SPES POOL\|submissions held\|SPES GPU: fault\|backend stopped\|small pages" $f | cut -c1-190 | tail -12; echo "held back: $(grep -a -c 'held back' $f) crashes: $(grep -a "CRASH .* sig" $f | sed -E 's/.*CRASH ([A-Za-z_.]*).*/\1/' | sort | uniq -c | tr '\n' ' ')"
rm -rf $S/peek-$n; tools/spes-root-peek.sh $S/peek-$n /private/var/tmp/spesvideo.txt /private/var/db/negronimetal/metal.log /private/var/db/negronimetal/shadows.txt /private/var/db/negronimetal/tune.txt /private/var/db/negronimetal/draws.txt /private/var/db/negronimetal/names.txt 2>&1 | tail -1
cat $S/peek-$n/spesvideo.txt | head -20; echo "RUN DONE"
