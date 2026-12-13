#!/usr/bin/env bash
# Pushes a failed build's log to the branch ci-logs (logs/<job>.log), so it can be read with plain git.
set -uo pipefail
job=$1; log=$2
[ -f "$log" ] || echo "no log written" > "$log"
tmp=$(mktemp -d)
cp "$log" "$tmp/$job.log"
git config user.name kira; git config user.email build@local
git fetch origin ci-logs 2>/dev/null && git checkout -B ci-logs origin/ci-logs 2>/dev/null || git checkout --orphan ci-logs
git rm -rq --cached . 2>/dev/null || true
mkdir -p logs && tail -c 400000 "$tmp/$job.log" > "logs/$job.log"
echo "run $GITHUB_RUN_ID $(date -u)" > "logs/$job.run"
git add logs/$job.log logs/$job.run
git commit -qm "Log of failed $job build, run $GITHUB_RUN_ID"
for i in 1 2 3; do git push -f origin ci-logs && break; sleep 5; git fetch origin ci-logs; done
