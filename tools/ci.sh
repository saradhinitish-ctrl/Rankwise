#!/usr/bin/env bash
# One command that runs every check that can run on this machine. Exit non-zero on any failure.
set -euo pipefail
cd "$(dirname "$0")/.."
DART="${DART:-dart}"
echo "== tokens =="; python3 tools/gen_tokens.py >/dev/null; git diff --quiet -- app/lib/design site/src/styles 2>/dev/null || echo "(tokens regenerated)"
echo "== contrast =="; python3 tools/contrast.py | grep -c '^ok' ; python3 tools/contrast.py >/dev/null
echo "== grain =="; python3 tools/make_grain.py >/dev/null
if [ -d app/test ] && ls app/test/*.dart >/dev/null 2>&1; then echo "== dart tests =="; (cd app && $DART test); fi
if [ -d shared/firebase/tests ] && [ -f shared/firebase/package.json ]; then echo "== rules tests =="; (cd shared/firebase && npm test --silent); fi
if [ -f tools/verify_questions.py ]; then echo "== questions =="; python3 tools/verify_questions.py; fi
echo "ALL CHECKS PASSED"
