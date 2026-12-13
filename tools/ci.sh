#!/usr/bin/env bash
# One command that runs every check that can run on this machine. Exit non-zero on any failure.
set -euo pipefail
cd "$(dirname "$0")/.."
export PATH="${FLUTTER_HOME:-/home/user/tools-cache/flutter}/bin:$PATH" PUB_CACHE="${PUB_CACHE:-/home/user/tools-cache/pub}" CI=true FLUTTER_SUPPRESS_ANALYTICS=true
echo "== tokens =="; python3 tools/gen_tokens.py >/dev/null; git diff --quiet -- app/lib/design site/src/styles 2>/dev/null || echo "(tokens regenerated)"
echo "== contrast =="; python3 tools/contrast.py | grep -c '^ok' ; python3 tools/contrast.py >/dev/null
echo "== grain =="; python3 tools/make_grain.py >/dev/null
echo "== assets =="; tools/sync_assets.sh
if [ -d app/test ] && ls app/test/*.dart >/dev/null 2>&1; then echo "== vectors (independent python check) =="; python3 tools/check_vectors.py | grep -c "^ok"; python3 tools/check_vectors.py >/dev/null; echo "== dart analyze =="; (cd app && flutter analyze --no-pub); echo "== dart tests =="; (cd app && flutter test); fi
if [ -d shared/firebase/tests ] && [ -f shared/firebase/package.json ]; then echo "== rules tests =="; (cd shared/firebase && npm test --silent); echo "== sync tests (emulators, 10,002 messages) =="; (cd shared/firebase && npm run test:sync --silent); fi
if [ -f tools/verify_questions.py ]; then echo "== strings scan (7.1) =="; python3 tools/strings_scan.py | tail -1
  echo "== questions =="; python3 tools/verify_questions.py; fi
echo "== health codes (24.6) =="; python3 tools/health_codes.py
echo "== health report schema (24.8) =="; python3 tools/validate_health.py app/build/health/*.json
if [ -f site/package.json ]; then echo "== website (26) =="; ([ -d site/node_modules ] || (cd site && npm ci --silent)); python3 tools/site_prep.py >/dev/null; (cd site && npx astro build >/dev/null); bash tools/site_check.sh; fi
echo "ALL CHECKS PASSED"
