#!/usr/bin/env bash
# Puts one built file on the website: site/public/dl/<name>, and its URL and size in release.json.
# Usage: publish-file.sh mac|android <file> [feed]. Each build job calls it, so neither waits for the other.
# [feed] is the signed update feed (mac.xml or android.json); it goes to site/public/updates/, where the apps look.
set -euo pipefail
kind=$1; src=$2; feed=${3:-}
VERSION=$(sed -n 's/^version: \([0-9.]*\)+.*/\1/p' app/pubspec.yaml)
ext=$([ "$kind" = mac ] && echo dmg || echo apk)
name="Rankwise-$VERSION.$ext"
cp "$src" "$RUNNER_TEMP/$name"
[ -n "$feed" ] && cp "$feed" "$RUNNER_TEMP/feed-$(basename "$feed")"
git config user.name kira; git config user.email build@local
for i in 1 2 3 4 5; do
  git fetch -q origin main && git checkout -q -B pub origin/main
  mkdir -p site/public/dl site/public/updates
  rm -f site/public/dl/Rankwise-*."$ext"
  cp "$RUNNER_TEMP/$name" "site/public/dl/$name"
  if [ -n "$feed" ]; then mkdir -p site/public/updates; cp "$RUNNER_TEMP/feed-$(basename "$feed")" "site/public/updates/$(basename "$feed")"; fi
  python3 - "$kind" "$VERSION" "$name" <<'PY'
import json, os, sys
kind, v, name = sys.argv[1:]
p = 'site/src/data/release.json'
r = json.load(open(p))
r['version'] = v
r[kind] = {'url': f'/dl/{name}?b={os.environ["GITHUB_RUN_ID"]}', 'bytes': os.path.getsize(f'site/public/dl/{name}')}
json.dump(r, open(p, 'w'), indent=2); open(p, 'a').write('\n')
PY
  git add -A site/public site/src/data/release.json
  git commit -qm "Downloads for $VERSION: $kind (GitHub Actions run $GITHUB_RUN_ID)"
  if git push -q origin HEAD:main; then
    echo "published $name"
    # Vercel blocks deployments of commits pushed by Actions. A Deploy Hook (Vercel > Project > Settings > Git >
    # Deploy Hooks), saved as the VERCEL_DEPLOY_HOOK secret, deploys the newest main regardless.
    if [ -n "${VERCEL_DEPLOY_HOOK:-}" ]; then curl -fsS -X POST "$VERCEL_DEPLOY_HOOK" >/dev/null && echo "asked Vercel to deploy"; fi
    exit 0
  fi
  sleep $((i * 4))
done
echo "could not push $name to main"; exit 1
