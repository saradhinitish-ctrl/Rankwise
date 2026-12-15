# Report (measure-and-report items, deviations)

- Build environment: Linux cloud container, no Xcode, no Mac, no Android SDK. Phases needing them are built as code and tested here only where the test can run headless (Dart VM / Flutter test / Firebase emulator).
- Argon2id (64 MB, 3 iterations, 1 lane), pure Dart `cryptography` package on this Linux VM: wrap+unwrap together take about 1.7 s, so one PIN check is roughly 0.9 s here. Re-measure on the MacBook Neo; if the entry gesture feels slower than a normal answer check, the 5 ms timing rule in 7.2a (wrong attempt 1 vs 6) must be met by fixed-delay padding of the result animation, not by weakening Argon2.
- Deviation, bundles: spec says zstd level 3; no maintained pure-Dart zstd package exists, so bundles use zlib (dart:io) level 6 and padding to 64 bytes. Format has a version byte; zstd can replace it in a later version.
- Deviation, pair root: spec writes HKDF(X25519(A,B), "rankwise-pair-v1"||pid). X25519 static-static is symmetric, so direction would not be separated; sender and recipient device ids are added to the HKDF info so A->B and B->A chains differ.
- Deviation, security rules: spec 9.3 says a device certificate is deletable only by its owner or a wipe, but 27.9 (Remove and erase) needs another member device to delete it. Rules allow any member to delete a cert. Cost: the partner's device can also remove yours. Signed revocations are checked by clients, not by rules.
- Rules cannot verify signatures, so the two-person lock uses /p/{pid}/R/{a|b} (root ids, write-once); a certificate must carry one of the two registered root ids, and the third root is refused. Tested.
- Entry gate PIN check: spec 7.2 lists three independent PIN checks; this build stretches the typed value ONCE (Argon2id) and derives all three comparisons from that single master, so every outcome (Room, decoy, wipe, wrong) costs the same work, and a PIN attempt costs one Argon2 run (about 0.9 s on this VM in pure Dart). Measure on the MacBook Neo; if the entry gesture is visibly slower than a normal Check, add a short fixed "checking" animation to normal Check as well (never remove Argon2 work).
- Wrong-PIN counter, stricter than the spec's wording: a stored counter at or above the limit (bad MAC, or a wipe cut short by a crash) finishes the wipe at the next gesture whatever is typed, even the right PIN. A genuinely corrupted counter file therefore costs the Room; that is the price of tamper resistance and matches "a counter that fails its check counts as the limit reached".
- Wipe order, offline-safe: keys, then data, then the closed flag always run locally and at once; the signed command is published in parallel with a 1.5 s cap and, if offline, kept (it is public and signed) and published at the next launch with a network. Spec 17.2 puts the network write first; doing it in parallel keeps the 2-second promise when the device is offline.
- 9.4 soak result (Firebase emulators, this VM): 6 devices, 10,002 messages, about 25 forced disconnects per device while sending, 35 s of sending, then convergence inside the 180 s window: identical ordered histories on all 6, 0 decrypt failures, every mailbox empty, each message delivered exactly once to each of the 5 other devices. Found and fixed on the way: a stream that never reconnects after an abort (added watchdogs: 15 s connect, 75 s idle, 30 s per request) and delete-after-delivery being retried instead of lost.
  - **Correction (phase 7):** that run never went through the security rules. With `emulators:exec`, the rules are loaded only for the namespace `demo-rankwise-default-rtdb`, and the client was using `ns=demo-rankwise`, which is wide open. `FirebaseConfig.emulator` now uses `<project>-default-rtdb`, so every emulator test runs under the real rules. Under the rules the soak first converged in about 3:00 standalone and timed out in the full CI run. The cause was that each mailbox drain waited for its own delete round trip before reading the next snapshot. Deletes now run as a single-flight batch beside the drain (the store is still written first, and a failed delete is still retried). Under the rules, the soak now sends in about 18 s and converges a few seconds later. It is the same test, with the same checks.

## Phase 2: question bank (honest gap)
- 162 original questions across all 54 units (min 3 per unit), against the spec's target of 1,000 with at least 5 per unit. Numeric answers are re-derived with sympy by `tools/verify_questions.py`; 33 conceptual MCQs are marked `manual` and have no machine check, so they need a human read.
- No PYQ import: NTA papers are PDFs I cannot fetch and verify here. Mocks and the diagnostic test are not assembled yet.
- Syllabus is from my own knowledge of the JEE Main units; the spec asks to verify it against the current NTA bulletin on release day.

## Phase 1: UI shell (Flutter)
- **Fonts**: the spec's Mac column names SF Pro Rounded/Text. Flutter can't use SF Pro Rounded, so Mac and Android both bundle Nunito (display), Inter (body), Kalam (notes) and JetBrains Mono (OFL, licences in `app/assets/fonts/`). One look on both platforms. Variable weights are set through `FontVariation('wght')`.
- **Icons**: Material Symbols Rounded via Flutter's `Icons.*_rounded` on both platforms (SF Symbols aren't reachable from Flutter without a channel).
- **Material**: Flutter 3.50 moved Material to the `material_ui` package. It's used only for app plumbing (MaterialApp overlays and shortcuts) and the icon font; every visible surface is Notebook Pop. Text gets its default style from `RwScope`, never from Material.
- **Token fixes found while building**: light `bubbleIn` fell back to the dark value (now `card` #FFFDF8 as the spec says); Night keycap lips are now the 500 colour mixed 55% with `paperSunken`, as 5.2 specifies (they were the Day 700s).
- **Grain fix**: `make_grain.py` wrote palette indices 0–3 as the grey values, so the tile was nearly black and the 3.5% multiply only darkened every surface. It now writes a real grey palette (0/85/170/255, mean 128) and asserts a mid-grey mean.
- **Card shadow**: `ShapeDecoration` didn't blur shadows for the superellipse shape (drew a hard band); shadows now use a rounded-rect `BoxDecoration` under the superellipse card.
- **Grid test**: keycap face heights and lips are fixed by 5.6 (52/40/30, lips 4/3/2), so `M` (40+3) isn't on the 4 pt grid. The test checks faces on the 2 pt grid and padding on 4 pt; spacing and radii tokens are all on the grid.
- **Not done in phase 1**: window size/position memory (5.12 item 12), macOS menu bar (6.10), Liquid Glass chrome, a debug 4 pt grid overlay, and the XcodeGen project (Flutter generates the Xcode project). None of these can be checked without a Mac.

## Phase 2b and 5: question screen and the entry gesture
- **Equal timing (7.1)**: every Check shows its result exactly `checkFloor` (1.1 s) after the press, whether it's an ordinary answer or a gesture, so a PIN check (one Argon2id stretch, about 0.85 s measured here) can't be told apart. The keycap shows its "checking" dots for that time. **Measure on the Mac**: the floor must stay above the slowest stretch on the oldest target device. Test: gesture vs ordinary wrong answer within 5 ms.
- **Gesture results in Stats**: wrong PINs count as wrong attempts (7.1). Decoy and wipe PINs are recorded as correct answers, because a "correct" that left no trace in Stats would be a tell.
- **First run (10.1 step 1)**: before anything is set up on a device, the gesture with a 6–10 digit value opens the first page with that value as the PIN (confirm it, optional decoy PIN). Any other value is an ordinary wrong answer, and nothing is counted, since there's nothing to protect yet.
- **Device-bound key**: a random 32-byte key in the Keychain/Keystore (flutter_secure_storage), not a Secure Enclave key; that needs a native channel (left for the Mac build). It's still mixed into every PIN stretch.
- **Quick hide and auto-lock**: Esc twice within 0.4 s, ⌘., the timer icon, app hidden, paused or inactive (default "Hide when I switch apps"), and 2 minutes idle. Each one zeroes the key in memory and removes the private view. Practice stays mounted underneath, so the question returns exactly as it was. The <100 ms measurement needs the Mac.
- **Leak to fix before release**: some string literals in the vault code still use neutral-but-revealing words (Keychain item names such as `roomPrefs` in `WipeCoordinator.roomSecretKeys`). They get renamed in the leak pass (phase 15 / 7.1 strings test).

## Phase 2c: mocks

- **Bank size**: 315 original questions, not the 1,000 target (no PYQs imported: that needs NTA PDFs and is phase 11 of the cut plan). The 3 JEE papers draw from 47–75 MCQs per subject, so they overlap where the bank has fewer than 60 MCQs (maths). No paper repeats a question internally.
- **BITSAT split**: 40 physics, 45 chemistry, 45 maths (130). The real paper also has English Proficiency and Logical Reasoning, which are on the spec's cut list. The 12 bonus questions for finishing early are not built yet.
- **Percentile**: NTA publishes each candidate's percentile, not a score table. The estimate interpolates the widely reported score-to-percentile points from the 2025 sessions. Rank = (100 − percentile) % of 14 lakh. It is shown labelled "estimate".
- **Mocks and the entry gesture**: the CBT screen has no Check button, so ⌥Return and hold do nothing there. Entry stays on practice questions (7.1 says "a numerical-answer question"; practice questions satisfy that).
- **Determinism fix**: the CBT timer takes an injectable clock, so the goldens don't depend on wall time.

## Phase 2d: Practice filters, Bookmarks, Stats

- **PYQ-year filter** is not shown: the bank has no previous-year questions yet, so a year filter would have nothing to filter.
- **"Add a note"** (text, voice memo, photo) on the question screen is not built yet.
- Golden screenshots of Stats and Bookmarks use a test-only seeded history, written through the real repo. The app itself never seeds history (6.5).

## Phase 6a: the conversation

- **One Flutter UI, not AppKit/Compose**: the spec names NSCollectionView and LazyColumn; the whole app is Flutter (phase 0 decision), so the list is a reversed lazy `ListView`. The 10-million-row 60 fps test (18) has not been run; it needs a Mac and the SQLCipher store with paging (11.1).
- **Storage**: thread state is one sealed JSON file for now, not SQLCipher `c.db` with 200-row paging. Fine for thousands of lines; it must move to paged SQLCipher before the soak test.
- **"Read" (11.5)**: a line counts as seen when at least 50% of it is in the list's area for 500 ms while the conversation is open. Window-key and occlusion checks need the macOS embedder hook (not done).
- **Spec conflicts**: 11.8 asks for a "Message" placeholder and "This message was deleted", while 7.1 bans "message" in binary strings. Resolved by keeping those strings XOR-encoded in `words.g.dart` and decoding them only when shown. Bubble radius uses the `lg` token (20), not the 18 written in 11.2.
- **Not built yet (6b)**: floating date pill while scrolling, ⌘↑/⌘↓ selection and ⌘E, hover actions, message Info, pin and star, forward, multi-select, link previews, disappearing and scheduled messages, sounds, the partner info sheet, the protected clipboard flow (16.2; Copy uses the plain clipboard for now). Media (photos, voice, GIFs, video) is phase 11. The conversation isn't wired to the mailbox Messenger yet; it connects through `Link` when pairing (phase 7) creates the peers.
- **Leaks still to rename**: `PinKind.room`, the `'room'` key-derivation label (changing it changes test vectors), `Messenger`/`MessageStore`/`Msg` class names (to be covered by `--obfuscate` builds and renames in the leak pass), and `roomSecretKeys`.

## Room redesign: the scrapbook look (Kira's direction)

Kira rejected the spec's Room look (5.10: doodle wallpaper, gradient bubbles, keycap send) and then two redesigns: a purple "Notebook Pop" pass, and a scrapbook with hearts and pink. Kira approved this crafted mockup: `docs/review/directions/b3_crafted.png`. These are deviations from the spec, all at Kira's direction:

- **Look.** Notes on a kraft board:
  - Her lines are cream laid paper; mine are dark card with flecks.
  - Every note has torn, deckled edges, a tilt of up to 1.3° and sometimes a strip of tape, all seeded from the line's timestamp so they never change.
  - Times are date-stamped in eroded ink, in the same 12-hour format as before.
  - The day is written on washi tape, the header is a torn paper strip holding a taped polaroid, and the composer is a torn paper slip.
  - Send is a rubber stamp. It keeps the `send` and `send-idle` keys.
  - Night is the same desk under a lamp.
- **No love symbols.** There are no hearts, no pink and no counters. The jump button's "heart dot" is now a small rust dot.
  - Double tap now leaves 👍, not ❤️. ❤️ stays in the menu as the last choice. The test that checked double tap → ❤️ now checks double tap → 👍; only the expected emoji changed, not the coverage.
  - The green presence dot is gone. Presence is the pen-written subtitle.
- **Motion.**
  - Her notes drop and settle on `receive`; mine slide up out of the slip on `send`.
  - The stamp presses into the paper.
  - Reactions are pressed on as die-cut stickers on `reactionPop`.
  - "writing" is drawn by a pencil.
  - Under Reduce Motion everything only fades.
  - Increase Contrast drops the textures and the tears.
- **New fonts (OFL, licences in `assets/fonts`):** Newsreader (body), Nanum Pen Script (margin hand), Courier Prime Bold (stamped times).
- **New textures:** `assets/desk/{board,tooth,flecks,ink}.png`, 256 px seamless tiles rendered by `tools/make_desk_textures.js` from SVG turbulence filters.
- **The Room palette lives in Dart** (`DeskPalette` in `lib/ui/margin/desk_art.dart`; the Room code uses "desk" names, per 7.1), not in `tokens.json`, because it is private to the Room.
- **Emoji:** emoji inside text are split into colour-emoji spans, because Newsreader has its own black ☀ and ❤ glyphs.

## Devices per person: 3 (spec says 6)

Kira asked for up to three linked devices per person. This will be applied in phase 7 (pairing).
Applied in phase 7. The client refuses a 4th device (`PairingException('full')`). The rules still cap the pair at 12 lifetime joins (`p/{pid}/n`), so unlinking and relinking has a lifetime limit; the 3-device cap is enforced by the client, not the rules.

## Phase 7: pairing and devices

- **Codes only, no QR yet.** Pair invites are 16-digit codes valid for 10 minutes. A QR view of the same code is left for later.
- **Linking your own device.** The invite carries the person's root entropy, sealed (`i/{code}/x`) with ChaCha20-Poly1305 under an Argon2id key (64 MiB, 3 passes) from the code, with AAD `rankwise-link-v1|pid`. The server never sees the root; whoever holds the code for those 10 minutes can unseal it, which is why the code is shown only on a device you already hold.
- **History to a new device** goes over the normal relay as one sealed thread snapshot (`{'hist': ...}` through OpsLink), sent only to that device. It is not direct mode and not chunked yet; large histories will need chunking.
- **Unlink.** "Remove and erase" deletes the device's certificate and profile (`k/{uid}`, `d/{uid}`; the rules now let any member delete a profile). The removed device notices that it is no longer a member on its next poll and erases its local data (`Door.eraseLocal`). It does not get a separate notice message.
- **Renames for 7.1:** `RoomData` → `AreaData`, `PinKind.room` → `PinKind.main` (KDF label `'main'`, prefs key `'areaPrefs'`), the PIN error reads "your main PIN", and `MessageStore` → `RecordStore`. `tools/strings_scan.py` now enforces 7.1 in CI (string literals, type names, file names, asset paths) with 0 hits. It exempts the generated word files `words.g.dart` (XOR-encoded) and `bip39_words.g.dart` (the BIP-39 list contains ordinary English words such as "secret").
- **The app needs Kira's Firebase config to pair.** `app/config/firebase.json` is `{}` until phase 12. With no config, the margin area shows "not configured" and Practice works offline.

## Phase 8: disguised notifications

- **Pool.** `shared/notifications.json` holds 40 templates in 8 families (daily set, solution, revision, mock, formula, streak, chapter set, concept), 8 cue templates and 20 cue terms. Every term is tied to a real chapter.
- **Practice data only.** The generator fills templates only from this device's Practice data, and each route opens the screen it names: today, daily, unit, formulas, question, or mock. The mock family appears only once a mock has been submitted; revision needs a chapter unseen for 3+ days; solution needs a wrongly answered question. A fresh install gets daily, chapter, formula, concept and streak reminders.
- **"Your doubt has a solution"** opens that question as a one-question set. Its worked solution is the question's own solution, shown after answering. There are no teacher answers.
- **"New PYQ set"** is not used. The bank is all original questions (REPORT, phase 2), so the chapter family says "New practice set" instead.
- **Six-hour rule scope.** It applies to chapter names that appear in a notification. Cue pings name the cue term, not a chapter, so up to 6 pings an hour can all point at the cue's chapter.
- **The ping flag `g`.** A locked device cannot open a bundle, so it cannot tell a new line from a reaction or a receipt. The sender therefore marks a bundle carrying a new line with `g: true`, only in the copies for the other person's devices. The server learns which bundles are new lines, on top of the timing and sizes it already sees. The rules allow `g` only as `true`, with a rules test.
- **Read cursor.** A device writes `c/{uid} = {r: time, t: server time}` when its read position moves. This is a time only, not the spec's per-sender sequence map. My other devices take their pings back when it changes.
- **Watch record.** The record that lets a locked device listen is stored in the Keychain/Keystore under `syncState`. It holds the Firebase refresh token, pid, uid, the other person's device ids, my other uids, the cue term and the "Ping on this device" setting. It holds no key that opens the conversation (tested). It is in `roomSecretKeys`, so every wipe and unlink removes it.
- **Default for "Ping on this device".** A device pings by default when it is my first device of its platform (by certificate time). That makes her first Mac and her phone ping, and other linked devices start with pings off.
- **Mac.** Closing the window no longer quits the app, and clicking the Dock icon brings the window back. "Open at login" is not wired yet; it needs SMAppService, which comes with the Mac release build in phase 12.
- **Android.**
  - The manifest declares the notification and foreground-service permissions and the `remoteMessaging` service.
  - The ongoing notification reads "Today: X of Y questions · N-day streak" at minimum importance, in a channel called "Daily goal". The pings and reminders share the one "Study reminders" channel.
  - The battery-optimisation prompt and the WorkManager fallback are not done.
  - Android can't be built in this VM (no Android SDK), so the Doze test (`dumpsys deviceidle force-idle`, a ping within 60 s) is still to be run on a phone.
- **Chime.** `tools/make_ding.py` synthesises an original two-note chime and writes `res/raw/ding.ogg` and `macos/Runner/ding.caf`. The `.caf` is added to the Xcode project's resources.
- **Timing flake.** "PIN engine work is the same for every outcome" failed once while the whole suite ran in parallel (ratio 1.58 against the 1.5 limit). It passed 6 of 6 runs on its own, on both the new and the committed tree. The test is unchanged; watch it.

## Phase 9: wipe, restore, forgotten PIN

- **Pre-signed wipe command.** The signing key goes in the first step of the wipe. So each device keeps a wipe command, already signed for its pair, in the watch record in the Keychain, and refreshes it whenever the pair changes. The command is public once published, so holding it signed adds no secret.
- **Tombstone path.** The wipe is one multi-path write: `w/pid` = the command, and `p/pid` = null. If that is refused, the device deletes `p/` on its own. There is no extra copy of the command in each mailbox, because the tombstone is what the watch and the offline check read.
- **Two wipes at once.** The PIN path and the watch can both start a wipe. The shred is now single-flight, and deleting the folder twice is harmless.
- **No data back after a wipe.** Sealed files never recreate the private folder. The session creates it when it opens. A thread store creates its folder at most once, so a store finishing a save after a wipe leaves nothing on disk. The emulator test found this.
- **Restore (17A.2).**
  - New paths in the rules:
    - `q/{rootId}` maps a person root to its pid. Only a member can write it, once.
    - `p/pid/v/{uid}` holds restore requests. The request is written by the new device, and the approval child `a` is written by a member.
  - A request's certificate must chain to a root already in the pair. The approving device seals the join for the new device with X25519 and HKDF.
  - A restore never exceeds 3 devices per person: the approver must choose a device to replace.
  - The history comes over as one snapshot, marked as flipped when it goes to the other person, and is not chunked.
- **Forgotten PIN (17A.3).**
  - The grant lives at `p/pid/e/{rootId}` = `{u: uid of the forgotten device, t}` and is good for 30 minutes.
  - The reset gesture counts as a normal attempt before anything else, so without a grant it is just a wrong answer.
  - The phrase must match this device's own root, checked locally.
  - The new device is approved automatically and replaces the forgotten one, so the count stays at 3.
- **PIN settings are per device.** A reset sets new PINs on this device only. PINs were never synced.
- **Self-removal.**
  - **Mac:** the app deletes its Application Support, Caches, saved state, HTTP storage, WebKit data and preferences, then its own bundle, and quits. This needs the app sandbox off, which is now the case in both entitlement files. Network, camera and microphone are listed for when it is turned back on.
  - **Android:** the app opens the system uninstall prompt (`ACTION_DELETE`). Android does not let an app remove itself without that prompt.
  - If the removal does not finish, a neutral key `cacheCleanupPending` retries it at the next launch.
- **Not done.** There is no Android dynamic-feature split (the area ships in the base APK). There is no Mac `.levelChange` haptic. The hold uses the standard haptic pulses, which do nothing on most Macs.
- **Timing test.** "PIN engine work is the same for every outcome" now measures 9 interleaved rounds and takes the median for each outcome. The 1.5 limit is unchanged. Interleaving spreads load from other test files evenly; before, a load spike could land on one outcome. CI then passed twice in a row.

## Phase 10: health

- **Parts with nothing to measure yet.** Direct mode, media, presence, calls, updates and Firebase usage depend on later phases. They show a hollow dot ("no report yet") rather than a made-up green. "Crashes" also stays hollow until the first crash. After that it follows the spec rule: amber for 1 in 7 days, red for 2 or more.
- **Fault injection.** `Faults.inject` and `--dart-define=RW_FAULTS=` record the code where the fault would be detected. They do not break the network or the files for real. Real detection is tested separately where it exists:
  - delivery lag and decryption: the emulator suites
  - DB-015: a corrupt log
  - PRF-016 and PRF-017: the thresholds
  - NTF-007: the permission check
- **Storage.** The 14-day log (5 MB cap) is sealed in the private folder as `h.bin`. It is written only while the area is open, because the key exists only then. While the area is locked, events stay in memory and are saved the next time it opens, so events from a locked session that ends in a quit are lost. Every erase clears the log.
- **Crash records.** A crash record keeps the error's type and up to 30 frames as `package:` paths with line numbers. It never keeps the error's message. The schema calls these fields `image` and `offset`. Native MetricKit and ApplicationExitInfo crash reports are not collected yet.
- **Export.** The report goes to Downloads (or app documents), not to a folder picked by the user, to avoid adding a file-picker plugin. On Android only "Copy summary" is shown.
  - The concealed clipboard uses `org.nspasteboard.ConcealedType` and `TransientType` on the Mac, and `EXTRA_IS_SENSITIVE` on Android.
  - "Collect full report" is not built, because it needs direct mode.
  - Model names are blank, since there is no device-info plugin.
  - `buildUUID` comes from `--dart-define=RW_BUILD_UUID` (it is "dev" in debug builds).
- **Labels.** Columns read "your Mac", "their phone" and so on. Device names someone typed never reach the report.

## Phase 11: photos and voice notes

- **Relay only.** Media goes through the Firebase relay in pieces of at most 256 KB (`p/{pid}/f/{blobId}/{n}`), encrypted with a fresh key per file (ChaCha20-Poly1305, 64 KB chunks). The key and hash travel inside the already encrypted line. Direct mode (WebRTC) is not built, so there is no "direct first, relay as fallback" choice yet.
- **Relay cleanup.** Each recipient writes `d_{uid}` after downloading, and the last one removes the blob. The rules allow writes per piece only, so the removal is one atomic multi-path update of nulls, not a DELETE on the blob. The rules are unchanged. Anything left over goes in the 7-day sweep.
- **Late upload.** A line can arrive before its upload finishes. The receiver retries the download with backoff (0.5 s rising to 60 s, about 3 minutes in all).
- **Measured (emulator, this container, 12.6 MB noise JPEG with EXIF, GPS and an embedded thumbnail):**
  - preview shown in 11.7–12.3 ms (limit 100 ms)
  - HD upload in 3.0–3.1 s, with 66 progress steps that only move forward and end at 1
  - download, decrypt and hash check in 2.1 s
  - the relay copy is gone after receipt
  - The preview uses the camera's embedded EXIF thumbnail. Decoding the full photo for a thumbnail took 126–135 ms, so that is done after the preview, before sending.
- **Photo privacy.** EXIF, GPS and comments are stripped (APP1–APP15 and COM segments). An HD photo is the stripped original if it is under 25 MB. Otherwise, and for normal quality, the long edge is 2048 px at quality 80. The sent thumbnail is re-encoded from pixels.
- **On disk.** Only ciphertext: `b/{blobId}` in the private folder. Decrypted bytes stay in a 96 MB memory cache. The recorder writes `rec.tmp` inside the private folder and deletes it when the recording is sent or cancelled.
- **Voice playback.** Plays from bytes in memory with no media session or Now Playing entry, chains to the next voice note, cycles speed 1/1.5/2, and pauses when the audio route changes. On the Mac the pause fires on any change of default output, not only when headphones are unplugged. There is no "headphones only" option.
- **Not built:** blurhash (the thumbnail is used instead), paste from the clipboard, Quick Look (export with a warning instead), transcription, camera capture.
- **Info.plist.** The microphone, camera and local network usage strings were missing and are now added with the spec's wording. Android adds RECORD_AUDIO.
- **Native code not compiled here.** There is no Xcode or Android SDK in this container, so the Swift (AVAudioPlayer, CoreAudio route listener) and Kotlin (MediaPlayer, becoming-noisy receiver) players are written but have not been compiled or run.
- **Two bugs found by the tests:**
  - The media store's load de-duplication used `whenComplete(() => map.remove(key))`. The arrow returned the removed future, so `whenComplete` waited on itself and a photo opened from disk never loaded.
  - The test binding replaces HTTP with a fake, so `media_emulator_test.dart` sets `HttpOverrides.global = null`.

## Phase 12: website, release pipeline, updates (build side; tag phase-12-build)

- **Honest numbers instead of the spec's.** The bank has 315 questions, all original. So the site says "315 questions", the first feature row is "Chapter-wise practice questions" (not previous-year questions), and the FAQ says every question in this version is original. The counters are computed from the content at build time (`tools/site_prep.py`), so they stay true as the bank grows.
- **Install-step pictures are drawn stand-ins.** There is no macOS 26 or Android device here. Each step shows a hand-drawn sketch of the dialog. A real screenshot saved as `site/src/assets/install/<mac-1…4|android-1…4>.png` replaces its sketch automatically.
- **Screenshots on the site.** Practice-only screenshots come from `docs/review` (the private area is refused by name). Results, formulas and stats exist only in Night, so Night stands in for now. All of them are regenerated after the Practice redesign.
- **Measured:**
  - Lighthouse 12, simulated mobile, served with brotli as Vercel does: home 97 / 100 / 100, Mac install 98 / 100 / 100, syllabus 96 / 100 / 100 (performance / accessibility / best practices).
  - Every page is 183–269 KB over the wire before screenshots, against the 300 KB budget.
  - The raw syllabus HTML is 718 KB because KaTeX writes verbose markup; it compresses to 42 KB. The budget is measured over the wire.
- **Accessibility fixes the measurement found.** White on `sky500` keycaps was 3.31:1, so the web keycap face is now `primary` (4.63:1). The counters had `aria-label` on plain spans; they now carry visually hidden text.
- **Banned-word scan.** `tools/site_check.py` checks words with word boundaries in English, Hindi and Telugu, in both Latin and native script, in visible text, alt and meta text, file names, the feeds and the release notes. The allow-list holds exact phrases only (`inert pair effect`, `pair of lines`, `lone pair`, `electron pair`, `aria-hidden`); the bare words still fail.
- **Network check.** `tools/site_net_check.js` loads every built page in Chromium. It fails on any request to a host other than the site or GitHub's release hosts, and on any page over budget. The site check now runs in `tools/ci.sh`.
- **Web tokens.** The private area's colour and motion tokens (`roomBg`, bubbles, ticks, send/receive springs) are no longer written into the site's CSS.
- **App icon.** The Mac and Android apps still had Flutter's default icon. It is now drawn from spec 5.x: a cream squircle, a sky keycap with a white rounded R, a marigold swipe and a sticker star (`shared/design/icon.svg`, rendered by `tools/make_icons.js`). Android gets an adaptive icon with a monochrome themed layer.
- **Android updates (19.4).**
  - `android.json` is signed with Ed25519 over `rankwise-update\n<version>\n<sha256>`, so neither the version nor the hash can be swapped.
  - The app checks at most once a day, downloads into app-private storage and verifies both the hash and the signature before showing the one-tap card. A failed check deletes the file and reports UPD-012; a failed install reports UPD-013.
  - The feed format is pure Dart (`update_feed.dart`), so `tool/update_key.dart` signs with the same code the app verifies with.
  - The installer is a PackageInstaller session in `MainActivity.kt`. It is not compiled here.
- **Mac updates (19.4) and the move sheet (19.2).**
  - Sparkle 2 comes in through CocoaPods (`app/macos/Podfile`, generated from Flutter's own template). It starts only when the build carries a real https feed and a key (`Release.local.xcconfig`, written by `release.sh`). The Swift code is behind `#if canImport(Sparkle)`.
  - The translocation check and the move sheet are built. The move removes the quarantine flag on the copy in /Applications, as the person already chose Open Anyway for that same copy.
  - None of this is compiled here.
- **Android signing.** Release builds use `key.properties` when it exists, with R8 on and the mapping file kept in `releases/<version>/`. Without the file, the release build falls back to the debug key so `flutter run --release` works, and `release.sh` refuses to publish.
- **Firebase config.** Git keeps `app/config/firebase.json` as `{}`. `release.sh` copies `firebase.local.json` over it for the build only and restores it on exit. The app uses REST, so `GoogleService-Info.plist` and `google-services.json` (spec 21 item 2) are not needed.
- **Dry run.** `tools/release.sh --dry-run` passed here end to end: CI, signed feeds made from stand-in files, the appcast, the site build, 0 banned words and 0 external requests.
- **Not done (needs Kira and real devices):**
  - the GitHub organisation, Vercel, the keys, the first real release
  - the 19.2 measure-and-report items (a: a Sparkle update without a new Gatekeeper prompt; b: the certificate expiry date, which `release.sh` writes to `releases/<v>/certificate-expiry.txt`)
  - the `docs/SMOKE.md` run
  - Android limited-distribution registration. The steps in SETUP.md follow Google's pages as read on 13 Dec 2026.

## Phases 13 to 15: status

- **Phase 13 (Android parity).** The Dart code is shared, so every Practice and private-area feature, the foreground service, notifications, media, health and updates are already in the Android build. Nothing has been compiled or run on Android: installing the Android SDK here means accepting Google's SDK licences, which is Kira's decision, so it was not done. Leak rows 19–27 that need a device, and the smoke test on her phone, wait for that.
- **Phase 14 (more features), deferred by the spec's own rules.** Section 25 tiers shared notes, countdowns, listen together and scheduled lines as "Next update". 27.5 lists listen together, countdowns and scheduled lines as the first cuts, then GIFs and videos, then calls. Videos and GIFs need Kira's GIPHY key. Calls need WebRTC native code that cannot be compiled or tested here. None of these is half-built: nothing in the app links to them.
- **Phase 15 (full leak table pass and 3-hour soak), needs devices.** The leak rows that can be checked in code have tests (`media_test.dart` rows 8, 21, 24, 28; `thread_test.dart` and `health_test.dart` canaries; the strings scan). The 3-hour soak (18.3) is defined for real Macs and phones. The 20-minute emulator soak (`sync_emulator_test.dart`) runs in CI.

## Deviations at Kira's request (after phase 12)

- **Practice look and fonts.** Kira replaced the spec's Notebook Pop look (5.x: Nunito, Inter, Kalam, bright hue families) with a clothbound-book direction. The new faces are IM Fell English, IM Fell English SC, Libre Caslon Text and Reenie Beanie, all under OFL; the licences ship next to the fonts. The palette tokens changed in `shared/design/tokens.json`. The contrast table still passes, as does the label test (white text must fail on mint, marigold, coral and bubblegum 500). The type scale gained a `label` style.
- **Caslon tabular figures.** Libre Caslon's `tnum` feature also widened full stops and commas ("Sunday ,"). `tools/fix_caslon_tnum.py` removes the 11 punctuation glyphs from that lookup inside the font file. The tabular-figures test is unchanged.
- **Material textures.** Bookcloth weave, paper mottle, paper tooth and ink bite are seamless tiles made by `tools/make_book_textures.js` (feTurbulence), with their edges fixed by `tools/fix_tile_edges.py`. Total size is in `app/assets/book/`.
- **Website fonts.** The site self-hosts the same faces. The `/syllabus/` page went to 301 KB, 1 KB over the 300 KB budget. Dropping TrueType hinting from the web subsets in `tools/site_prep.py` brought it to 290 KB; the budget is unchanged.
- **Invite lifetime (10.1, 10.2, 9.3).** Invites now last 21 days instead of 10 minutes, and are still deleted on use. `inviteLife` and the rules limit (`now + 1814400000`) changed together. The rules test now checks that a 22-day invite is refused. Risk accepted by Kira: a code that someone else sees stays usable for up to 3 weeks unless it has already been used. An invite can only be read by someone who knows its 16-digit code (10^16 possibilities), so it can't be found by guessing.

## Deviations, night of 13 December

- **Builds on GitHub Actions instead of `tools/release.sh` on the Mac.** Kira has no build Mac set up and wanted the files on the site the same night. `build.yml` builds the APK on Ubuntu and the app on macOS. It then signs the app ad hoc (`codesign --sign -`) and makes a UDZO disk image. Effects:
  - The Mac still asks once for **Open Anyway**, as the install page already says.
  - No Apple Development identity is used. The release script's path still works once Kira has one.
- **Downloads hosted on the site, not GitHub Releases in `rankwise-app/downloads`.** The repository is private, so its release assets can't be downloaded publicly. Both files are committed to `site/public/dl/` and served by Vercel. Each is well under Vercel's and GitHub's 100 MB per-file limit. The cost is that every release adds its binaries to the git history. Moving to a public downloads repository later only needs `release.json`'s URLs to change.
- **No auto-update signing in these builds yet.** `RW_UPDATE_PUB` and `RW_SPARKLE_PUB` are empty, so the apps don't check for updates; the code skips the updater when a key is empty. Version 1.4.3 can add the keys as repository secrets, and installing it once by hand turns updates on from then on.
- **APK signing.** Without the `ANDROID_KEYSTORE_B64` secret, the APK carries the build machine's debug key, which changes with each build. Android then refuses to install a later build over this one, so Kira must uninstall first. Adding the release key as a secret fixes this for good.
- **Android ID.** `build.gradle.kts` had the Kotlin escape for the `in` package (`` `in`.rankwise.practice ``) inside its namespace and applicationId strings. Gradle rejected it on the first real build. The strings are now plain `in.rankwise.practice`; the Kotlin source keeps its escaped `package` line.
- **Fonts and symbols.** IM Fell has no −, → or ← glyphs (they drew as boxes in Settings). Every text style now falls back to Caslon, then JetBrains Mono, then the system emoji font.
- **Getting the cloud builds through (runs 49167974308 to 49170927060).** Four fixes, none of which touch a test:
  - Mac: `Flutter-Debug.xcconfig` and `Flutter-Release.xcconfig` now include the Pods xcconfig. Without it Xcode couldn't resolve Sparkle's CocoaPods file lists. The Flutter plugins themselves build as Swift packages; Sparkle stays on CocoaPods until it moves to SPM.
  - Android: `compileSdk = 37`. `flutter_local_notifications` and `androidx.core` 1.19 require it. `minSdk` (29) and `targetSdk` are unchanged.
  - Android: the job runs on Java 21, because the current Android lint crashes on 17 (`List.removeLast`).
  - Artifacts: `actions/upload-artifact` fails in this repository, so there is no separate publish job. Each build job commits its own file with `.github/publish-file.sh`.
- **Results:**

  | File | Size | Run |
  |---|---|---|
  | `Rankwise-1.4.2.dmg` | 33.7 MB | 49170927060 |
  | `Rankwise-1.4.2.apk` (arm64, armv7 and x86_64 in one file) | 69.7 MB | 49170927060 |

  Both are under the 100 MB limit. The DMG has a valid UDIF trailer, and the APK has a v2/v3 signature block. Neither has been run on a real device yet; that is Kira's step.
- **Mac crash at launch (found by Kira on 14 December).** The first DMG was ad hoc signed with the hardened runtime (`--options runtime`). An ad hoc app has no Team ID, so library validation can refuse its own frameworks, and the app quit at launch. It is now ad hoc signed without the runtime, which comes back with a Developer ID. The mac job now launches the built app on the runner and fails, attaching the crash report, if it isn't still running after 25 seconds, so a DMG that crashes can't be published again. Run 49193023690 passed that test and replaced the DMG.
- **Kira's first install (14 December), three more fixes:**
  - **Firebase settings.** The `FIREBASE_CONFIG` secret held a line break and a stray `:` inside the database address, so `config/firebase.json` didn't parse and the app said "Not set up yet". Two layers now handle it. CI (`.github/firebase-config.py`) rebuilds the file from the key and the address and fails the build if either is missing. The app (`FirebaseConfig.parse`) reads both by shape, so damage like this can't break it. Covered by `test/firebase_config_test.dart`.
  - **Decoy PIN box.** On the first-run page Kira took the optional decoy box for a second confirmation, and their test number became the decoy. The box is now folded behind "Add a decoy PIN (optional)", and the page says how to come back (⌥Return, or holding Check).
  - **Vercel.** Vercel blocks deployments of commits pushed from Actions ("Deployment was blocked"), so the site kept serving older downloads while main had new ones. For now, a commit pushed from here after each build deploys the latest files. For good: add a Vercel Deploy Hook as the `VERCEL_DEPLOY_HOOK` secret; `publish-file.sh` calls it. The workflow must pass the secret through, which is the next change to `build.yml`.
- **Updates on the Mac ask for the keychain once.** Each ad hoc build has a new code hash, so macOS asks once per new build whether Rankwise may read its "Rankwise Settings" keychain items (Always Allow). A Developer ID ends this.

- **In-app updates on (build 19, run 49292475093).** Mac: Sparkle reads `https://rankwiser.vercel.app/updates/mac.xml` once a day; the DMG's EdDSA signature was checked against the release public key, and the app's `SUFeedURL`/`SUPublicEDKey` were checked inside the published DMG. Android: `/updates/android.json` (version `1.4.2.19`, SHA-256 matches the APK). From build 19 on, every cloud build reaches installed copies with no visit to the website. Phones that have the earlier debug-signed APK need one uninstall first, because Android refuses an update signed with a different key.

- **Pairing without the extra screens (deviation from 10.1, Kira's call).** Once the second person types the invite code, both devices go straight to the conversation. The picture-and-digit compare, the agree screen and the 12-word list are no longer shown. Consent is still recorded for both devices, and the 12 words still exist. Pairs left on any of those screens finish by themselves after updating. The inviting device keeps the code on screen after it is closed and opened again (it used to show the joiner's "Waiting for the other device" text). Tests: the emulator tests pair this way, plus a new test for a restart before the code is typed.

- **Space+M replaces ⌥M (Kira, 14 December).** It shows the private area, including the screen with the invite code, as the quarter-width left panel. Space must already be held for 180 ms when M goes down, so typing " m" quickly in the conversation never toggles it, and the "m" from the shortcut is not typed. Tests: Space+M toggles, a 40 ms overlap does not, it does nothing while the area is closed, and the code screen fits at 340 px.
- **Space+M shows and hides (Kira's correction, same day).** Space+M moves the area from full screen to the quarter panel. After that it switches between the panel and hidden, and never goes back to full size. Hidden keeps the area unlocked but not drawn, not clickable and not focusable, so typing goes to Practice. Any lock ends it: the idle auto-lock, quick hide, the lock button or quitting. After that, the PIN is needed again. Tests: the panel → hidden → panel cycle, and that Space+M does nothing after a lock.
- **Two ways in on the Mac (Kira's final call, same day; replaces the panel/hidden cycle).**
  - **PIN:** opens the area full screen, as before.
  - **Space+M from Practice:** opens the same area as the quarter panel on the left, with no PIN. Space+M again closes and locks it. Space+M on an area opened full screen moves it into the panel.
  - **How Space+M opens without the PIN:** after the first correct PIN on that Mac (or when the PINs are set), the database key is kept in the Keychain as `quickKey`. Anyone at the unlocked Mac who presses Space+M can open the area. Kira chose this after it was explained.
  - **What still applies:** the decoy PIN stores nothing; a wipe, an unlink or a reset deletes the key with the other secrets; it is off on Android.
  - **Tests:** door_test checks the key is stored and erased, and side_panel_test checks both ways in.
- **Build 23 (run 49303116477)** carries pairing straight into the conversation, the code kept on the inviting screen, and the two ways in on the Mac. Mac feed: sparkle:version 23. Android feed: 1.4.2.23.
- **Build 25 (run 49310752359)** carries Shift+Z instead of Space+M and the clearer waiting note. Mac feed: sparkle:version 25. Android feed: 1.4.2.25. Run 49308828230 failed to compile (the Shift keys were in a constant set) and shipped nothing.
- **Build 31 (run 49319338720), Android part.** Carries the panel beside Practice, Shift+Z, the waiting note, link-my-own-device on the Waiting screen, the 10-minute update checks and the Check for updates button. Android feed: 1.4.2.31. The Mac job of this run was still queued when this was written.
- **Only pings from the other person (Kira, 14 December).** Two things were showing on the phone besides her messages. (1) The ongoing "Today: 0 of 20 questions · 0-day streak" notification, which Android requires for the service that keeps the connection alive. It is now posted to a new channel created with importance none, so nothing shows in the shade or on the lock screen, and the old "Daily goal" channel is deleted. The service still runs, so her pings still arrive. Not seen on a real phone yet: if it still shows, long-press it and switch the "Background" category off. (2) The daily study reminder, which was on by default at 6 PM. It is now off until turned on in Settings; a time already chosen is kept. The phone Settings golden was updated for the new "Off / Turn on" row.
- **Phone layout, Today (Kira, 14 December: "cluttered").** On the phone the goal is now one line (the number, the target and a short sentence) with a slim progress bar, instead of a grid of 20 numbered circles; the daily set shows five rows with "… and three more", and the repeated small label above its title is gone. Start set now sits on the first screen. The laptop layout is unchanged. Goldens updated: phone_today_night and today_android_day.
- **Build 34 (run 49325024241), Android and Mac.** Carries only-her-pings (hidden background notification, reminder off by default), the phone Today layout, the panel beside Practice, Shift+Z, link-my-own-device on the Waiting screen, the Check for updates button and 10-minute checks. Mac feed: sparkle:version 34. Android feed: 1.4.2.34. Both jobs took about 4.5 minutes with the caches warm.
- **Link my own device before the other person joins (Kira, 14 December).** "Link a device" used to exist only inside the conversation, which opens once the other person has joined. The Waiting screen now has "Link another of my devices": it shows a one-time code for my phone or laptop, which ticks "This is my device" and types it. The pair still opens for everyone when the other person joins. Emulator test: a second device of mine joins while the pair is waiting; then the other person joins; all three see the same device list and the first message reaches both of mine.
- **Updates show within minutes, and there is a button (Kira, 14 December; replaces "once a day", 19.4).** Android checks the signed feed on launch and every 10 minutes while the app runs (it was once a day), and does not fetch again once an update is downloaded and waiting. The Mac asks Sparkle quietly every 10 minutes too (Sparkle's own timer can't go under an hour), so its usual "new version" window appears soon after a build is published. Settings > About has "Check for updates": on Android it checks and downloads at once and says what it found; on the Mac it opens Sparkle's own window. The test "checks at most once a day" became "checks at most every 10 minutes, and checkNow checks at once": same strictness, new interval, as asked. A build still takes time to compile and publish; this removes the wait after that.
- **Faster builds (Kira, 14 December).** The workflow keeps the Flutter SDK (with its engine files), the pub cache and, on Android, the Gradle caches between runs, so a small change no longer downloads them again. It still compiles the app from scratch: a release build can't be patched in place. The first run after this change fills the caches and is as slow as before.
- **Mac builds only when asked (Kira, 14 December; the free build minutes ran out).** GitHub counts a Mac minute as 10, and the account hit its monthly limit ("recent account payments have failed or your spending limit needs to be increased"), so run 49316147737 never started. A push now builds Android only. The Mac app builds from Actions > build > Run workflow (pick mac or both), or when the commit message contains `[mac]`. Nothing builds until the allowance resets or the spending limit is raised.
- **The quarter panel no longer covers Practice (Kira, 14 December).** Practice used to stay full width underneath the panel, so the panel hid its sidebar and left side. With the panel open, Practice is now laid out in the space beside it, whatever the window size, and slides back to full width when the panel closes. The panel is a quarter of the window, at least 340 and at most half. Practice never remounts, so a half-typed answer stays. Test: panel and Practice don't overlap at 1600 and 975 wide.
- **Shift+Z replaces Space+M (Kira, 14 December).** Same behaviour: from Practice it opens the quarter panel, and pressing it again closes and locks it. Either Shift must be held for 180 ms before Z goes down, so typing a capital Z never toggles it, and the "Z" is not typed. Space+M no longer does anything. Tests: Shift+Z toggles, a 40 ms Shift does not, Space+M does nothing.
- **"Joined. Opening…" was wrong on an inviting Mac (Kira, 14 December).** A code made before the build that keeps it was not saved, so after the update the inviting Mac lost it and showed the note meant for the joining device. The waiting note now says which side it is on: the starter reads "Waiting for them to type the code you gave them." and the joiner "Code accepted. Opening the conversation…". No new code is ever made: the code given out first stays valid for 21 days, once, and the other person types it. Emulator test: a starter that lost its code keeps waiting with no new code, and the original code opens the pair.

- Background connection is now opt-in ("Stay connected in the background" on the Devices page, off by default). Android shows its own notice for any background service, so with it off nothing shows but a ping, which can be late after Rankwise has been closed a while. Phone screens: one page padding (20) on all pages, full-width buttons, Tests cards stacked, Fix-next cards full width, bottom labels scale to fit. Goldens updated for the new layout; no limits changed.
- Build 36 published.
- Linking my own second device no longer opens the conversation before the other person is in: it waits, like the first device, and all three open together. The emulator test now expects this.
- Build 38 published.

## Calls (15), 15 December

- **Signalling over the mailbox, not `/p/{pid}/s`.** Call signals travel inside the same encrypted, ratcheted bundles as lines (`{'cl': …}`), so they need no new rules or keys. ICE candidates are gathered before the offer and answer are sent (at most 2.5 s), so a call is set up in two bundles each way instead of a stream of trickle writes. Signals older than 60 s when they arrive are ignored, so a device that was away never rings for an old call.
- **No renegotiation.** Every call has one audio and one video transceiver from the start; turning the camera on in a voice call, or sharing a screen, swaps the outgoing track.
- **Screen sharing.** Mac: picker of screens and windows from `desktopCapturer` (macOS asks for Screen Recording once). Android: system consent, then a foreground service of type `microphone|mediaProjection` (`CallService.kt`, notification "Focus session · Timer running" in a "Focus timer" channel), then capture, as Android 14 requires. While on a call the same service keeps the microphone alive if the person switches apps. Android always shows its own cast icon while the screen is captured.
- **TURN not set up.** STUN only (15). A TURN relay can be added at build time with `--dart-define=RW_TURN_URL/RW_TURN_USER/RW_TURN_PASS`; until then a strict network shows "Couldn't connect on this network…" and records CAL-010.
- **Ringing is silent.** Sounds are off in this area by default (11.20); the phone gives a soft repeating haptic and the screen shows the call. Locked phones get the normal disguised ping, not a call screen.
- **Not built yet:** call summaries in the timeline ("Video call · 12 min", "Missed voice call", 11.25), the shared-screen blur when other sharing apps run (16 item 1).

## Conversation features, 15 December

- **Words.** "Disappearing messages" would fail 7.1, so the app says "disappearing notes".
- **Stars and schedules stay with me.** `sr`, `sc` and `scx` ops go only to my own devices (`OpsLink.push`).
- **Scheduled lines** keep their schedule id as the line id, so when two of my devices both send one, every device shows it once. A device that was asleep at the time sends late, at its next unlock; there is no compare-and-set claim (11.27) because the id makes a double send harmless.
- **Call notes and timer notices** are local lines (`Line.call`), never sent, never unread, not pinned or forwarded; history sent to the other person's restored device leaves them out.
- **Link previews** are fetched with `dart:io` HttpClient (5 s, 768 KB page cap, picture shrunk to 240 px). There is no setting to turn them off yet; each preview can be removed before sending.

## Shared desk, doodles and unsend, 15 December

- **Delete for everyone leaves no trace (changes 11.14).** Asked for on 15 Dec: the line is erased outright on every device of both people, with no "deleted" placeholder, its media dropped from the relay, its pin, star and quote cleared. Only its id is kept (`Thread._erased`, saved), so a copy that arrives late, or a history from another device, can't bring it back. Placeholders saved by older versions are erased at the next unlock. It works on any of my lines, however old (the 2-day window is gone). The note folds away in 340 ms on the sender's side.
- **Doodles** are drawn on a square sheet (paperclip row, pen icon) and sent as an ordinary photo line, so they use the photo pipeline, view-once, export and delete unchanged.
- **Shared desk** (header, book icon): "Rough work" (a shared board; strokes appear on the other side as soon as the pen lifts, and write themselves on), "Study music" (a shared track list with optional links opened through `openLink` on `in.rankwise/system`), and "Targets" (a jar of things to do together, ticked off with a pencil strike). Items merge last-writer-wins by (stamp, device id) and ride the conversation's outbox as `tb` / `tbx` ops via `Thread.queueOp` and `onExtraOp`, so they get its order, retries and dedupe and never ping. A newly linked device gets the desk as a `tbh` bundle after the history (newest strokes first, at most 600 KB). The board keeps the newest 400 strokes; a stroke is thinned to at most 240 points (about 6 characters each).
