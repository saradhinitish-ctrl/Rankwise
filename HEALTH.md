# HEALTH.md: error-code catalogue (spec 24.6)

Every code the app can record. `tools/health_codes.py` fails CI if the code emits a code that is not listed here.
Codes are stable: never reuse or renumber one. Fault injection works in debug builds only: `flutter run --dart-define=RW_FAULTS=NET-001,DLV-002`, or `Faults.inject` in tests.

The Dart code is the same on Mac and Android; platform files are named where they matter.

## NET-001

- **Row:** Firebase connection
- **Meaning:** Firebase disconnected while the device has a network. Amber while reconnecting under 2 min, red after.
- **Likely causes:** Expired or revoked refresh token; Firebase project config wrong (`app/config/firebase.local.json`); proxy or captive portal; RTDB stream dropped and not restarted.
- **Where to look:** `app/lib/sync/rtdb.dart` (`stream`, `_send`), `app/lib/sync/auth.dart` (`refresh`), `app/lib/margin/desk_session.dart` (`_guard`, `_poll1`). Same Dart code on Mac and Android.
- **Reproduce:** Stop the database emulator during `test/desk_session_emulator_test.dart`; or `--dart-define=RW_FAULTS=NET-001`.
- **Regression test to add:** `test_NET001_reconnectsAfterEmulatorRestart` in `test/desk_session_emulator_test.dart`.

## DLV-002

- **Row:** Delivery
- **Meaning:** Mailbox not emptying: bundles wait longer than 5 s (amber) or 60 s (red), or the delete batch keeps failing.
- **Likely causes:** Delete batch refused by the rules; drain queue stuck on an exception; device asleep (Android Doze) with no watch.
- **Where to look:** `app/lib/sync/messenger.dart` (`_drain`, `_kickDelete`, `start`).
- **Reproduce:** `test/sync_emulator_test.dart` soak with the network throttled; or `RW_FAULTS=DLV-002`.
- **Regression test to add:** `test_DLV002_mailboxDrainsAfterReconnect` in `test/sync_emulator_test.dart`.

## DEC-003

- **Row:** Decryption
- **Meaning:** A bundle could not be opened (unknown key, wrong sender, replay outside the window). Counted, then deleted so the mailbox cannot jam.
- **Likely causes:** Bundle from a device that was unlinked; chain state lost after a reinstall; clock skew beyond the skipped-key window.
- **Where to look:** `app/lib/sync/messenger.dart` (`_drain`), `app/lib/crypto/session.dart` (`RecvChain.keyFor`), `app/lib/crypto/bundle.dart`.
- **Reproduce:** `test/sync_emulator_test.dart` with a tampered envelope; or `RW_FAULTS=DEC-003`.
- **Regression test to add:** `test_DEC003_unknownSenderIsCountedAndDropped` in `test/sync_test.dart`.

## SEQ-004

- **Row:** Order and gaps
- **Meaning:** A gap in a sender's sequence did not fill within 30 s.
- **Likely causes:** A bundle deleted before it was stored; a device restored from an old copy.
- **Where to look:** `app/lib/margin/thread.dart` (`receive`, ordering), `app/lib/sync/store.dart`.
- **Reproduce:** Drop one bundle in a fake link in `test/thread_test.dart`; or `RW_FAULTS=SEQ-004`.
- **Regression test to add:** `test_SEQ004_gapIsRefetched` in `test/thread_test.dart`.

## P2P-005

- **Row:** Direct mode
- **Meaning:** Direct (peer-to-peer) mode never connects. Not built yet: nothing emits this code today.
- **Likely causes:** -
- **Where to look:** Not built yet.
- **Reproduce:** `RW_FAULTS=P2P-005`.
- **Regression test to add:** Added with direct mode.

## MED-006

- **Row:** Media
- **Meaning:** A media chunk is missing; the transfer is retried.
- **Likely causes:** Upload interrupted; chunk deleted early.
- **Where to look:** `app/lib/crypto/media.dart` (media transfer arrives in phase 11).
- **Reproduce:** `RW_FAULTS=MED-006`.
- **Regression test to add:** `test_MED006_missingChunkIsRefetched` (phase 11).

## NTF-007

- **Row:** Notifications
- **Meaning:** Notification permission is off for Rankwise.
- **Likely causes:** User turned notifications off; Android 13+ permission never granted.
- **Where to look:** `app/lib/practice/os_notices.dart` (`permitted`), `app/lib/main.dart` (`Background.start`).
- **Reproduce:** Deny the permission in system settings; or `RW_FAULTS=NTF-007`.
- **Regression test to add:** `test_NTF007_permissionOffShowsRed` in `test/health_test.dart`.

## NTF-008

- **Row:** Notifications
- **Meaning:** Android killed the foreground service that keeps the watch alive.
- **Likely causes:** Battery optimisation; OEM task killers; missing `FOREGROUND_SERVICE_REMOTE_MESSAGING`.
- **Where to look:** `app/lib/practice/os_notices.dart` (`keepAlive`), `android/app/src/main/AndroidManifest.xml`.
- **Reproduce:** `adb shell am kill in.rankwise.practice` while locked; or `RW_FAULTS=NTF-008`.
- **Regression test to add:** `test_NTF008_serviceRestarts` (needs a device).

## PRS-009

- **Row:** Presence and typing
- **Meaning:** Active/typing signals have not updated for over 2 minutes.
- **Likely causes:** Signal writes refused; stream stopped.
- **Where to look:** `app/lib/sync/signals.dart`.
- **Reproduce:** `RW_FAULTS=PRS-009`.
- **Regression test to add:** `test_PRS009_signalsResumeAfterReconnect`.

## CAL-010

- **Row:** Calls
- **Meaning:** A call failed to connect (ICE failed, or no media path within 25 s of answering).
- **Likely causes:** A strict network (college or office Wi-Fi, some carrier NAT) that needs a TURN relay; one side offline mid set-up.
- **Where to look:** `app/lib/margin/call.dart` (CallSession), `app/lib/margin/call_rtc.dart` (ICE servers, connection state).
- **Reproduce:** `RW_FAULTS=CAL-010`, or `CallMedia.connected` emitting false in a test.
- **Regression test:** `test_CAL010_callThatNeverConnectsFailsAndReports` in `test/call_test.dart`.

## HIS-011

- **Row:** History completeness
- **Meaning:** A linked or restored device is still missing history from another device.
- **Likely causes:** History snapshot not sent (sender offline); flipped history refused.
- **Where to look:** `app/lib/sync/ops_link.dart` (`sendHistory`, `_arrived`), `app/lib/margin/desk_session.dart` (`_refresh`, `_historyFor`).
- **Reproduce:** `test/wipe_emulator_test.dart` 17A.2 with the approver offline; or `RW_FAULTS=HIS-011`.
- **Regression test to add:** `test_HIS011_historyArrivesWhenSenderReturns`.

## UPD-012

- **Row:** Updates
- **Meaning:** A downloaded update failed its signature check and was not installed. Updates arrive in phase 12.
- **Likely causes:** Wrong signing key; tampered download.
- **Where to look:** Updater (phase 12).
- **Reproduce:** `RW_FAULTS=UPD-012`.
- **Regression test to add:** `test_UPD012_badSignatureRejected` (phase 12).

## UPD-013

- **Row:** Updates
- **Meaning:** An update could not be installed.
- **Likely causes:** Disk full; permission denied.
- **Where to look:** Updater (phase 12).
- **Reproduce:** `RW_FAULTS=UPD-013`.
- **Regression test to add:** `test_UPD013_installFailureReported` (phase 12).

## FBQ-014

- **Row:** Firebase usage
- **Meaning:** This month's Firebase use is above 80% of the free plan (saver mode on); red above 95%.
- **Likely causes:** A loop re-sending history; large media through the relay.
- **Where to look:** `app/lib/sync/rtdb.dart` (byte counter).
- **Reproduce:** `RW_FAULTS=FBQ-014`.
- **Regression test to add:** `test_FBQ014_saverModeAt80`.

## DB-015

- **Row:** Local database
- **Meaning:** A local sealed file failed to open or parse.
- **Likely causes:** Disk corruption; a write cut off mid-way; wrong key after a reset.
- **Where to look:** `app/lib/margin/desk_session.dart` (`SealedFile`), `app/lib/margin/sealed_store.dart`, `app/lib/health/health.dart` (`load`).
- **Reproduce:** Flip a byte in `cache/s/h.bin`; or `RW_FAULTS=DB-015`.
- **Regression test to add:** `test_DB015_corruptFileIsReported` in `test/health_test.dart`.

## PRF-016

- **Row:** Performance
- **Meaning:** Frames missed their budget: 5+ in an hour is amber, repeated hours red.
- **Likely causes:** Heavy rebuilds; large images decoded on the UI thread.
- **Where to look:** `app/lib/main.dart` (frame timings), the screen open at the time.
- **Reproduce:** `RW_FAULTS=PRF-016`.
- **Regression test to add:** `test_PRF016_hitchesTurnAmber` in `test/health_test.dart`.

## PRF-017

- **Row:** Performance
- **Meaning:** Opening the private area took over 2 s.
- **Likely causes:** Slow key stretch on old hardware; large history decode.
- **Where to look:** `app/lib/ui/margin/margin_area.dart`, `app/lib/margin/desk_session.dart` (`open`).
- **Reproduce:** `RW_FAULTS=PRF-017`.
- **Regression test to add:** `test_PRF017_slowOpenReported` in `test/health_test.dart`.

## CRS-018

- **Row:** Crashes
- **Meaning:** An unhandled error: 1 in 7 days is amber, 2 or more red. The report keeps the error's type and code locations only.
- **Likely causes:** Any bug.
- **Where to look:** The top frames of the crash; `app/lib/main.dart` (`FlutterError.onError`, `PlatformDispatcher.onError`).
- **Reproduce:** `RW_FAULTS=CRS-018`.
- **Regression test to add:** A test named after the crashing function.

## WIP-019

- **Row:** Local database
- **Meaning:** A wipe tombstone was seen but the local wipe did not finish.
- **Likely causes:** Keychain delete failed; folder locked by another process.
- **Where to look:** `app/lib/vault/wipe.dart` (`checkTombstoneAndWipe`, `run`), `app/lib/sync/pair_wipe.dart`.
- **Reproduce:** `test/wipe_emulator_test.dart` with a read-only folder; or `RW_FAULTS=WIP-019`.
- **Regression test to add:** `test_WIP019_wipeRetriesUntilDone`.
