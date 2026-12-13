#!/usr/bin/env bash
# 26.7: banned words in everything published, then a real browser load of every page: no third-party request, and every
# page under 300 KB before screenshots. Fails the release on any problem.
set -euo pipefail
cd "$(dirname "$0")/.."
targets=(site/dist)
[ -n "${RW_RELEASE_NOTES:-}" ] && targets+=("$RW_RELEASE_NOTES")
[ -d "releases" ] && targets+=(releases)
echo "== banned words =="
python3 tools/site_check.py "${targets[@]}"
echo "== network and weight =="
node tools/site_net_check.js site/dist
