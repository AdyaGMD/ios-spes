#!/bin/bash
# Build the kernel of a pushed branch on GitHub and fetch it: ci-kernel.sh BRANCH OUTDIR [RUNNER...]
# Starts one run per runner type, takes the first success, cancels the others, and starts a run again when
# GitHub had no machine for it (that is not a build failure). Exits 1 when the code does not build.
set -euo pipefail
[[ $# -ge 2 ]] || { sed -n 2,4p "$0" >&2; exit 2; }
repo=AdyaGMD/ios-spes; branch=$1; out=$2; shift 2; [[ $# -gt 0 ]] || set -- macos-15 macos-15-intel
[[ ! -e $out ]] || { echo "$out exists" >&2; exit 1; }
start() { gh workflow run xnu.yml -R $repo --ref "$branch" -f runner="$1" | grep -oE '[0-9]+$' | tail -1; }
runs=(); kinds=("$@"); tries=0
for k in "$@"; do runs+=("$(start "$k")"); done
echo "runs: ${runs[*]} (${kinds[*]})"
win=; end=$(( $(date +%s) + 7200 ))
while [[ -z $win && $(date +%s) -lt $end ]]; do
  sleep 20
  for i in "${!runs[@]}"; do
    s=$(gh run view "${runs[$i]}" -R $repo --json status,conclusion --jq '.status+" "+.conclusion' 2>/dev/null || echo unknown)
    case "$s" in
      'completed success') win=${runs[$i]}; break ;;
      'completed cancelled')   # xnu.yml keeps one run per branch and runner: a newer one replaced this
        echo "run ${runs[$i]} was cancelled (a newer run of $branch?)" >&2; exit 1 ;;
      'completed failure'|'completed startup_failure')
        # a run that never got a machine has no steps
        n=$(gh api "repos/$repo/actions/runs/${runs[$i]}/jobs" --jq '[.jobs[].steps[]?]|length')
        if [[ $n -gt 0 ]]; then
          echo "run ${runs[$i]} failed to build:"; gh run view "${runs[$i]}" -R $repo --log-failed 2>/dev/null | grep -E 'error:|FAILED|Error ' | head -20
          for r in "${runs[@]}"; do gh run cancel "$r" -R $repo >/dev/null 2>&1 || true; done; exit 1
        fi
        tries=$((tries+1)); [[ $tries -le 8 ]] || { echo 'no machine after 8 tries' >&2; exit 1; }
        runs[$i]=$(start "${kinds[$i]}"); echo "no machine for ${kinds[$i]}; new run ${runs[$i]}" ;;
    esac
  done
done
[[ -n $win ]] || { echo 'timeout' >&2; exit 1; }
for r in "${runs[@]}"; do [[ $r == "$win" ]] || gh run cancel "$r" -R $repo >/dev/null 2>&1 || true; done
t=$(mktemp -d); gh run download "$win" -R $repo -n xnu-kernel -D "$t"
(cd "$t" && shasum -a 256 -c SHA256SUMS); mkdir -p "$(dirname "$out")"; mv "$t" "$out"
echo "run $win -> $out"
