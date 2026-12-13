#!/usr/bin/env bash
# 19.4: builds both apps, signs them, publishes the GitHub release, writes the update feeds into the site, checks the
# site and deploys it. Run on the Mac from the repo root:   tools/release.sh [--dry-run]
#
# Needs (all outside git; see SETUP.md):
#   RW_SITE            the site address, e.g. https://rankwiser.vercel.app
#   RW_UPDATE_KEY      path to the Android update key (dart run tool/update_key.dart new <file>), kept offline
#   RW_SPARKLE_PUB     Sparkle's public EdDSA key (printed by Sparkle's generate_keys; the private half is in the keychain)
#   RW_SIGN_IDENTITY   the "Apple Development: ..." identity name from `security find-identity -p codesigning`
#   app/config/firebase.local.json   {apiKey, databaseUrl} of the real Firebase project
#   app/android/key.properties   storeFile, storePassword, keyAlias, keyPassword for rankwise-release.jks
#   releases/<version>/notes.md  release notes about Practice only, one line per item
#   gh (logged in, org rankwise-app), vercel (logged in), Xcode, CocoaPods
#
# --dry-run: runs every check, builds the feeds and the site into a temporary folder, and publishes nothing.
set -euo pipefail
cd "$(dirname "$0")/.."
ROOT=$PWD
DRY=0
[ "${1:-}" = "--dry-run" ] && DRY=1
REPO=rankwise-app/downloads

say() { printf '\n== %s ==\n' "$*"; }
die() { printf 'release: %s\n' "$*" >&2; exit 1; }

VERSION=$(sed -n "s/^const appVersion = '\(.*\)';/\1/p" app/lib/ui/screens/settings.dart)
PUBVER=$(sed -n 's/^version: \([0-9.]*\)+.*/\1/p' app/pubspec.yaml)
[ -n "$VERSION" ] && [ "$VERSION" = "$PUBVER" ] || die "appVersion ($VERSION) and pubspec ($PUBVER) differ"
NOTES=releases/$VERSION/notes.md
DMG=Rankwise-$VERSION.dmg
APK=Rankwise-$VERSION.apk
BASE_URL=https://github.com/$REPO/releases/download/v$VERSION

say "checks for $VERSION"
[ -f "$NOTES" ] || die "write $NOTES first (Practice only)"
RW_RELEASE_NOTES=$NOTES python3 tools/site_check.py "$NOTES"
if [ $DRY = 0 ]; then
  [[ "$(uname)" = Darwin ]] || die "build on the Mac"
  : "${RW_SITE:?set RW_SITE}" "${RW_UPDATE_KEY:?set RW_UPDATE_KEY}" "${RW_SPARKLE_PUB:?set RW_SPARKLE_PUB}" "${RW_SIGN_IDENTITY:?set RW_SIGN_IDENTITY}"
  [ -f app/android/key.properties ] || die "app/android/key.properties is missing: the APK would carry the debug key"
  [ -f app/config/firebase.local.json ] || die "app/config/firebase.local.json is missing: the apps could not pair"
  [ -f "$RW_UPDATE_KEY" ] || die "no update key at $RW_UPDATE_KEY"
  for t in flutter gh vercel xcrun hdiutil codesign pod; do command -v $t >/dev/null || die "$t is not installed"; done
  gh auth status >/dev/null 2>&1 || die "run gh auth login"
  [ -z "$(git status --porcelain)" ] || die "commit everything first"
  gh release view "v$VERSION" --repo $REPO >/dev/null 2>&1 && die "v$VERSION is already published; bump the patch version"
else
  RW_SITE=${RW_SITE:-https://rankwiser.vercel.app}
  if [ -z "${RW_UPDATE_KEY:-}" ]; then
    RW_UPDATE_KEY=$(mktemp -d)/dry.update-key
    (cd app && dart run tool/update_key.dart new "$RW_UPDATE_KEY" >/dev/null)
  fi
fi
UPDATE_PUB=$(cd app && dart run tool/update_key.dart public "$RW_UPDATE_KEY" | tail -1)

say "tests"
bash tools/ci.sh

OUT=$(mktemp -d)
mkdir -p "releases/$VERSION"
DEFINES=(--dart-define=RW_SITE="$RW_SITE" --dart-define=RW_UPDATE_PUB="$UPDATE_PUB" --dart-define=RW_BUILD_UUID="$VERSION-$(date +%s)")

if [ $DRY = 0 ]; then
  # The real Firebase values go in for the build only; git keeps the empty placeholder.
  cp app/config/firebase.local.json app/config/firebase.json
  trap 'git checkout -- app/config/firebase.json app/macos/Runner/Configs/Release.local.xcconfig 2>/dev/null || true' EXIT
  say "Mac"
  printf 'RW_UPDATE_FEED = %s/updates/mac.xml\nRW_SPARKLE_PUB = %s\n' "$RW_SITE" "$RW_SPARKLE_PUB" > app/macos/Runner/Configs/Release.local.xcconfig
  (cd app && flutter build macos --release "${DEFINES[@]}")
  APP=app/build/macos/Build/Products/Release/Rankwise.app
  # One Apple Development identity for the app, Sparkle and every helper (19.2), hardened runtime on.
  find "$APP/Contents/Frameworks" -type d \( -name "*.framework" -o -name "*.app" -o -name "*.xpc" \) -print0 2>/dev/null |
    sort -rz | xargs -0 -I{} codesign --force --options runtime --timestamp=none --sign "$RW_SIGN_IDENTITY" {}
  codesign --force --options runtime --timestamp=none --entitlements app/macos/Runner/Release.entitlements --sign "$RW_SIGN_IDENTITY" "$APP"
  codesign --verify --deep --strict "$APP"
  security find-certificate -c "$RW_SIGN_IDENTITY" -p | openssl x509 -noout -enddate > "releases/$VERSION/certificate-expiry.txt"
  STAGE=$OUT/dmg; mkdir -p "$STAGE"; cp -R "$APP" "$STAGE/"; ln -s /Applications "$STAGE/Applications"
  hdiutil create -volname Rankwise -srcfolder "$STAGE" -ov -format UDZO "$OUT/$DMG"
  cp -R app/build/macos/Build/Products/Release/Rankwise.app.dSYM "releases/$VERSION/" 2>/dev/null || true
  SPARKLE_BIN=$(find app/macos/Pods -path "*Sparkle/bin" -type d | head -1)
  ED=$("$SPARKLE_BIN/sign_update" "$OUT/$DMG")  # prints: sparkle:edSignature="..." length="..."

  say "Android"
  (cd app && flutter build apk --release "${DEFINES[@]}")
  cp app/build/app/outputs/flutter-apk/app-release.apk "$OUT/$APK"
  cp app/build/app/outputs/mapping/release/mapping.txt "releases/$VERSION/mapping.txt" 2>/dev/null || true
else
  say "dry run: stand-in files instead of builds"
  head -c 2000000 /dev/urandom > "$OUT/$DMG"
  head -c 3000000 /dev/urandom > "$OUT/$APK"
  ED='sparkle:edSignature="dry-run" length="2000000"'
fi

say "feeds"
SITE_UPD=site/public/updates
[ $DRY = 1 ] && SITE_UPD=$OUT/updates
mkdir -p "$SITE_UPD"
(cd app && dart run tool/update_key.dart sign "$RW_UPDATE_KEY" "$VERSION" "$OUT/$APK" "$BASE_URL/$APK" | sed -n '/^{/,/^}/p') > "$SITE_UPD/android.json"
PUBDATE=$(LC_ALL=C date -u '+%a, %d %b %Y %H:%M:%S +0000')
python3 - "$SITE_UPD/mac.xml" "$VERSION" "$BASE_URL/$DMG" "$ED" "$PUBDATE" "$NOTES" <<'PY'
import html, sys
out, version, url, ed, date, notes = sys.argv[1:]
items = [l.strip('-* \t\n') for l in open(notes, encoding='utf-8') if l.strip('-* \t\n')]
desc = '<ul>' + ''.join(f'<li>{html.escape(i)}</li>' for i in items) + '</ul>'
open(out, 'w').write(f'''<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
  <channel>
    <title>Rankwise</title>
    <item>
      <title>Rankwise {version}</title>
      <sparkle:version>{version}</sparkle:version>
      <sparkle:shortVersionString>{version}</sparkle:shortVersionString>
      <sparkle:minimumSystemVersion>15.0</sparkle:minimumSystemVersion>
      <pubDate>{date}</pubDate>
      <description><![CDATA[{desc}]]></description>
      <enclosure url="{url}" type="application/octet-stream" {ed} />
    </item>
  </channel>
</rss>
''')
PY

say "site data"
python3 - "$VERSION" "$BASE_URL" "$DMG" "$APK" "$OUT" "$NOTES" "$DRY" <<'PY'
import datetime, json, os, sys
v, base, dmg, apk, out, notes, dry = sys.argv[1:]
rel = 'site/src/data/release.json'
r = json.load(open(rel))
r.update(version=v, mac={'url': f'{base}/{dmg}', 'bytes': os.path.getsize(f'{out}/{dmg}')},
         android={'url': f'{base}/{apk}', 'bytes': os.path.getsize(f'{out}/{apk}')})
log_path = 'site/src/data/changelog.json'
log = [e for e in json.load(open(log_path)) if e['version'] != v]
items = [l.strip('-* \t\n') for l in open(notes, encoding='utf-8') if l.strip('-* \t\n')]
log.insert(0, {'version': v, 'date': datetime.date.today().isoformat(), 'notes': items})
if dry == '1':
    print('dry run would write', json.dumps(r))
else:
    json.dump(r, open(rel, 'w'), indent=2); open(rel, 'a').write('\n')
    json.dump(log, open(log_path, 'w'), indent=2, ensure_ascii=False); open(log_path, 'a').write('\n')
PY

say "site"
python3 tools/site_prep.py >/dev/null
(cd site && npx astro build >/dev/null)
python3 tools/site_check.py site/dist "$SITE_UPD" "$NOTES"
node tools/site_net_check.js site/dist

if [ $DRY = 1 ]; then
  say "dry run done"
  echo "feeds in $SITE_UPD:"; cat "$SITE_UPD/android.json"; head -20 "$SITE_UPD/mac.xml"
  exit 0
fi

say "publish"
gh release create "v$VERSION" "$OUT/$DMG" "$OUT/$APK" --repo $REPO --title "Rankwise $VERSION" --notes-file "$NOTES"
(cd site && vercel deploy --prod --yes)
git add site/src/data site/public/updates "releases/$VERSION/notes.md"
git -c user.name=kira -c user.email=build@local commit -qm "Release $VERSION"

say "summary"
cat <<EOF
Rankwise $VERSION is out.
  Mac:      $BASE_URL/$DMG  ($(du -h "$OUT/$DMG" | cut -f1))
  Android:  $BASE_URL/$APK  ($(du -h "$OUT/$APK" | cut -f1))
  Feeds:    $RW_SITE/updates/mac.xml  $RW_SITE/updates/android.json
  Kept:     releases/$VERSION/ (dSYM, R8 mapping, certificate expiry)
EOF
