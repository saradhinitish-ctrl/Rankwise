#!/usr/bin/env bash
# Pushes a failed build's log to the branch ci-logs-<job> (logs/<job>.log), so it can be read with plain git.
set -uo pipefail
job=$1; log=$2
[ -f "$log" ] || echo "no build log: the job failed before the build step (setup, checkout or toolchain)" > "$log"
tmp=$(mktemp -d)
tail -c 400000 "$log" > "$tmp/$job.log"
echo "run $GITHUB_RUN_ID $(date -u)" > "$tmp/$job.run"
git config user.name kira; git config user.email build@local
git checkout -q --orphan "ci-logs-$job"
git rm -rfq --cached . >/dev/null 2>&1 || true
mkdir -p logs && cp "$tmp/$job.log" "$tmp/$job.run" logs/
git add -f "logs/$job.log" "logs/$job.run"   # *.log is ignored in the repo
git commit -qm "Log of failed $job build, run $GITHUB_RUN_ID"
for i in 1 2 3; do git push -qf origin "HEAD:ci-logs-$job" && break; sleep 5; done
