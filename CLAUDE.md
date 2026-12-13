# CLAUDE.md

Rankwise: a Flutter app for macOS and Android (JEE/BITSAT practice), with a Firebase RTDB backend over REST. The full spec is `SPEC.md`. Build notes are in `PROGRESS.md`, and deviations and measurements in `REPORT.md`.

## Ground rules
- Never weaken a test. Fix the code, or make a flaky measurement steadier without loosening its limit.
- No user-visible string, type name or asset path may contain the words that `tools/strings_scan.py` forbids (spec 7.1). Run the scan.
- Release notes and the website talk about Practice only.
- No secrets in the repo. `app/config/firebase.local.json` and the signing keys stay out of git.

## Commands
- Everything: `bash tools/ci.sh`. It runs analyze, the Dart tests, the rules tests, the emulator sync tests, the strings scan, the questions check, the health codes and the report schema.
- Emulator tests only: `cd shared/firebase && npm run test:sync`.
- Screenshots for review: `tools/export_review.sh`.

## When given a health report (spec 24.7)
1. Read `health-<date>.md`, then `health-<date>.json` (schema `rankwise.health/1`, `shared/health.schema.json`). List the red and amber items, worst first.
2. Symbolicate crashes: frames are `package:` paths with line numbers. For native frames, use the dSYM or R8 mapping in `releases/<version>/`.
3. Look up each code in `HEALTH.md`. Open the files it lists. Reproduce with the listed emulator test or with fault injection: `flutter run --dart-define=RW_FAULTS=<CODE>`, or `Faults.inject` in a test.
4. Fix it. Add a regression test named after the code (for example `test_DLV002_mailboxDrainsAfterReconnect`). Then run `bash tools/ci.sh`, the leak canary scan (the canary tests in `test/health_test.dart` and `test/thread_test.dart`) and a 20-minute short soak (`test/sync_emulator_test.dart`).
5. Bump the patch version (`appVersion` in `app/lib/ui/screens/settings.dart` and `pubspec.yaml`). Write release notes about Practice only. Run `tools/release.sh` to build and sign the DMG and the APK. Update `/updates/mac.xml` and `/updates/android.json`.
6. Print the files to upload to the website and a one-paragraph summary of what was fixed.

A new error code goes into `HEALTH.md` first. CI fails if the app can emit a code the catalogue does not list.
