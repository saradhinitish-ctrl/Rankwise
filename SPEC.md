# Rankwise: product and build spec (JEE practice for Mac and Android)

Version 3.0 (final) · 13 Dec 2026 · Every choice in this file is final unless a section says "measure and report". Hand the whole file to Claude Code and say: "Read SPEC.md from top to bottom, then follow section 28 from start to finish."

Three decisions shape everything below: **one Flutter codebase** builds both the Mac app and the Android app (section 4); **Macs never show notifications** (chat pings go only to Android phones, section 14); and **everything in this file is built in one day**, website included, with nothing left for a later session (sections 23 and 28).

Code names used throughout:
- **Practice**: the app everyone sees. A real JEE Main / BITSAT practice app called **Rankwise**.
- **Room**: the private two-person space inside it. Never named anywhere a user can see.
- **Health page**: section 24 (how to get Claude Code to find and fix problems).
- **Devices**: his MacBook Neo and his Android phone; her Mac(s) and her Android phone. Each person can link up to 6 devices (a laptop plus 5 more, Mac or Android, mixed), so up to 12 devices in total. Phones are where chat pings arrive; Macs sync while Rankwise is open.

---

## 0. How to use this spec with Claude Code

1. Make one private GitHub repo `rankwise` with: `app/` (the Flutter project: `lib/`, `macos/`, `android/`, `test/`, `integration_test/`), `shared/` (test vectors, content JSON, concept map, notification templates, Firebase rules), `site/` (the download website) and `tools/` (scripts).
2. Start Claude Code in the repo and say: "Read SPEC.md from top to bottom, then follow section 28 from start to finish. Do not start the next phase until every test in the current one passes. Never weaken a test to make it pass."
3. **Section 28 (the last section) is the step-by-step plan to follow from start to finish**, including when to ask Kira to do something and the final "it's done" message. Section 20 lists milestones and section 23 explains how everything fits in one day; section 28 puts them in order. Section 21 lists what only Kira can do. Section 26 is the download website. Section 27 covers the main risks and their fixes.
4. Every feature below has **Behaviour**, **Edge cases** where they matter, and a **Test**. A feature is done only when its test passes.
5. Every "disguise" item opens with **Protects against:** in plain English, then the technical detail.

---

## 1. Priorities, most important first

| # | Priority | Why it comes first |
|---|---|---|
| 1 | Nobody can tell the Room exists (disguise, leaks, quick hide, notifications) | One slip ends everything else |
| 2 | Messages always arrive, in order, and are never lost | A chat that drops messages is useless |
| 3 | No lag ever, even after hours of heavy chatting | Hush got laggy after 2 to 3 hours; this must never happen |
| 4 | Panic wipe works on every device, including offline ones | The "what if we get caught" promise |
| 5 | History survives a dead or lost device | Only the two of you can erase it |
| 6 | The chat feels better than WhatsApp and Instagram | Small polish details, section 11 |
| 7 | Practice feels like a real, well-made JEE app | It has to survive someone using it for 10 minutes |
| 8 | Stays on the Firebase free plan | No bills, no card on file |
| 9 | Needs almost no upkeep after the build day | You stop working on it after today |

### 1.1 Things you didn't ask for that make it the best app (ranked)

1. **Recovery phrase per person.** If your Mac dies, 12 words bring your identity back and your history is restored from her devices (section 17A). Without it a dead laptop means re-pairing from zero.
2. **Safety code check at pairing.** Four emojis both screens must match, so nobody can sit in the middle of your chat. Takes 5 seconds once.
3. **Idle auto-lock (default 2 minutes) and lock on sleep, lid close, screen lock and user switch.** Most getting-caught moments are an unattended open laptop.
4. **Decoy PIN and wipe PIN.** The decoy, typed under pressure, opens only Practice and marks the "answer" correct. The wipe PIN looks exactly the same to whoever is watching, and silently erases everything everywhere (7.2).
5. **Wrong-PIN limit.** More than five wrong PINs in a row on any device erases everything everywhere, with no warning or countdown that anyone could notice (7.2a).
6. **Storage that looks normal.** Practice downloads offline question packs so a few GB of app data looks expected (section 16, item 15).
7. **Firebase usage meter with automatic saver mode** so the free plan never runs out silently (section 9.8).
8. **Offline queue that never loses a message** and shows a clock until sent (section 11.9).
9. **Search across the whole history in under 300 ms** (section 11.18).
10. **Updates delivered through the Room itself**, signed, invisible to anyone else (section 19).
11. **Accessibility**: VoiceOver labels, Dynamic Type equivalent, Reduce Motion, keyboard-only use. Makes it feel professionally built.
12. **Message drafts saved per Room**, restored after lock, cleared on panic.
13. **Accurate "last seen" and four presence states** (section 11.13).
14. **Sounds and haptics that are quiet by default** and tuned, not stock.

---

## 2. Threat model

**Who we protect against**: family members or anyone who uses, borrows, checks or repairs these devices, sees a screen over a shoulder, or looks at notifications, backups, storage, Screen Time or app lists. Secondary: someone who takes a device away for a while.

**Not protected against**: Apple, Google or a government with legal access to the OS; malware already on a device; someone who knows the PIN; a camera pointed at the screen. Say this honestly in the Room's About screen (inside the Room only).

**What Google (Firebase) can see**: that up to 12 anonymous devices exchange encrypted blobs at certain times and sizes, and presence states (online, last seen). It never sees text, media, names or keys.

### 2.1 Disguise gaps and their fixes (summary; details in sections 7, 14, 16)

| Gap | Protects against (plain English) | Fix |
|---|---|---|
| Quick hide | Someone walks in: you press one key and the chat is gone, leaving a JEE question on screen | Esc Esc, ⌘. or the panic button, under 100 ms (7.4); Android: volume-down twice or leaving the app |
| Idle auto-lock | You walk away and forget the chat is open | Locks after 2 min idle, on sleep, lid close, screen lock (7.3) |
| Keychain entries | Someone opens Keychain Access and finds an odd entry | Every stored secret is labelled "Rankwise" or "Rankwise Sync" (16, item 9) |
| Permission pop-ups | macOS asks "allow microphone?" and the reason sounds strange | Every permission text is about studying (16, item 10) |
| Screen Time | Parents see hours in an unknown chat app | Only "Rankwise" appears; long hours look like heavy study (16, item 11) |
| Login Items | A strange item starts at login | Only "Rankwise" appears there, and only if you turn it on (16, item 12) |
| Clipboard | Copied message text gets pasted somewhere else later | Cleared after 60 s and on lock; hidden from clipboard-history apps (16, item 5) |
| Screenshots and screen sharing | A screenshot or a shared screen shows the chat | Room hides from captures where the OS allows; blurs when sharing apps run (16, item 1) |
| Firebase project and account | Someone sees a project named "secret chat" in an email or a Google account | Project "Rankwise Sync" in a separate Google account named like a study account (21) |
| Notifications | A banner shows her name or her message | Notifications look like JEE study reminders, no name, no text, no count (14) |
| App storage size | Settings shows a study app using 5 GB | Offline question packs explain it (16, item 15) |

---

## 3. Platform facts this spec relies on (researched 13 Dec 2026)

- **Firebase Spark (free) plan, Realtime Database**: 1 GB stored, 10 GB downloaded per month, 100 simultaneous connections (cannot be raised on Spark). Writes and uploads are not billed. Limits per database: about 1,000 writes/s, 64 MB/min written, 16 MB per write. **If any Spark limit is exceeded in a month, Firebase turns the database off until the next billing cycle** (Firebase Realtime Database FAQ). Section 9.8 makes sure that never happens.
- **Spark does not include Cloud Functions or Cloud Storage for Firebase** (both need the paid Blaze plan). So: no server code, no file bucket. All logic runs on the devices; media travels peer to peer or as small chunks in the Realtime Database.
- **Firebase Cloud Messaging is free** but sending a push needs a server credential, so this spec does not use it (section 14). Apple push (APNs) needs the paid Apple Developer Program, so it is not used either: Macs show no notifications at all.
- **macOS screen capture**: `NSWindow.sharingType = .none` hides a window from captures on macOS 26 (window not drawn), but ScreenCaptureKit ignored it on macOS 15.4 to 15.x. Apple's position: no public API guarantees capture prevention. Android's `FLAG_SECURE` reliably blocks screenshots, screen recording and the recents thumbnail.
- **Gatekeeper on macOS 15+**: right-click > Open was removed for unsigned downloads; the path is System Settings > Privacy & Security > Open Anyway. Files written by an app that is not quarantine-enabled are not quarantined.
- **Chat conventions checked**: WhatsApp edit window 15 minutes with "edited" label, delete for everyone within about 2 days, "This message was deleted", 5-second undo on delete for me. Telegram Desktop: ↑ edits your last message, ⌘↑/⌘↓ moves the reply target, Esc cancels. iMessage: the typed text becomes the bubble in one continuous motion (no copy appears in both places).
- **Design research**: MARKS by MathonGo (1M+ downloads, 2M+ questions solved daily) is the most-loved JEE practice app; students liked its earlier bright blue and disliked a 2025 recolour they called "depressing", and value filters (unattempted, by year). Physics Wallah designs around proficiency levels, study paths, level-up popups and XP. Telegram uses sky-blue accents, pale green outgoing bubbles and colourful patterned wallpapers that shift with each sent message. 2026 trends: tactile "squishy" buttons, warm soft-light palettes, kinetic numbers, texture over flat greys.
- **Android developer verification** (Android Developers FAQ, updated to 30 Nov 2026): enforcement began 30 Sept 2026 in Brazil, Indonesia, Singapore and Thailand; the global rollout, India included, is planned for 2027. After that, apps from unregistered developers install or update only through a one-time "advanced flow" or `adb`. A free **limited distribution account** (no fee, no government ID) lets a student register an app for up to 50 specific devices for personal use. `adb install` never needs registration. Decision in 19.3.
- **Android foreground services**: since Android 14 every foreground service needs a type. `remoteMessaging` ("transfer text messages from one device to another") needs the `FOREGROUND_SERVICE_REMOTE_MESSAGING` permission and has no runtime prerequisites; Android 15 added time limits only to `dataSync` and `mediaProcessing`, not to `remoteMessaging`.
- **Mac apps without a paid Developer ID** (Nov 2026 field report, cleveral.pl, and Sparkle docs): they can be distributed and self-updated with Sparkle's EdDSA signatures. Known traps and their fixes: an ad-hoc signature makes dyld refuse Sparkle.framework on downloaded copies (fixed here by signing everything with one Apple Development identity, so the Team IDs match); Gatekeeper needs "Open Anyway" once per install; Sparkle refuses to update an app running from a translocated path (fixed by moving the app to Applications on first launch, 19.2).
- **Vercel Hobby**: free, for non-commercial use; a CLI deployment uploads at most 100 MB of static files; old deployments are kept only 30 days. So big binaries do not live on Vercel (19.1).
- **Flutter on macOS with a free Apple account** (flutter_secure_storage docs and FlutterFire issue reports, checked 13 Dec 2026): anything that adds the `keychain-access-groups` entitlement (the data-protection Keychain, and Firebase Auth's Apple SDK, which needs Keychain Sharing) makes Xcode embed a development provisioning profile for the building Mac only, so the app **would not open on her Mac**. Decisions: no FlutterFire on any platform (Firebase is reached through its REST APIs from Dart, 4.3), and secrets on Mac use the legacy Keychain (`MacOsOptions(usesDataProtectionKeychain: false)`), which needs no entitlement.
- **Flutter deferred components** (removable code modules) on Android work only through Play Store delivery, so a sideloaded APK cannot drop the Room's code after a wipe; 17.4 handles this differently.
- **Firebase Realtime Database REST API** supports streaming with Server-Sent Events (`Accept: text/event-stream`, events `put`, `patch`, `keep-alive`, `cancel`, `auth_revoked`), multi-path `PATCH` updates and server timestamps (`{".sv": "timestamp"}`), but has no `onDisconnect`; presence therefore uses a heartbeat (9.5).
- **GIPHY API**: every key starts as a beta key limited to 100 calls an hour; a production key needs an application to GIPHY; GIPHY requires a visible "Powered by GIPHY" mark where its results show (11.29).

---

## 4. Architecture and stack (final)

### 4.1 One Flutter app for Mac and Android
- Flutter stable (newest on build day), Dart 3, one project in `app/` with targets `macos` and `android`. Bundle id and Android package `in.rankwise.practice`. Minimum macOS 15 (tested on macOS 26); minimum Android 10 (API 29), target the newest stable SDK.
- State: `flutter_riverpod`. Navigation: `go_router`. Code generation: `build_runner` with `freezed` and `drift_dev`.
- Release builds always use `--obfuscate --split-debug-info=build/symbols` (symbols kept out of the app, stored with each release for crash decoding).
- Mac window and menus: `window_manager` and Flutter's `PlatformMenuBar` for the real macOS menu bar (6.10). App Sandbox **off** (needed by Sparkle and by self-removal, 17.3); hardened runtime on; entitlements: network client, microphone, camera. **No** `keychain-access-groups` entitlement (section 3).

### 4.2 Packages (final list; Claude Code may add small utility packages, never a replacement for these)
| Job | Package |
|---|---|
| Local databases | `drift` on `sqlite3` 3.x, built with the **SQLCipher** source through the package's hook options (encrypted `c.db`, FTS5 included); `p.db` (Practice) uses plain SQLite |
| Crypto | `cryptography` + `cryptography_flutter` (Ed25519, X25519, HKDF-SHA256, HMAC-SHA256, ChaCha20-Poly1305, native-accelerated on macOS and Android); `sodium` (libsodium) only for Argon2id (`crypto_pwhash`, ALG_ARGON2ID13) |
| Secrets | `flutter_secure_storage` (Keychain on Mac with `usesDataProtectionKeychain: false`; Keystore-wrapped on Android) |
| Firebase | none from FlutterFire. A small Dart client in `lib/sync/` calls Firebase Auth REST (anonymous sign-up and token refresh) and Realtime Database REST with SSE streaming (4.3) |
| Calls and direct mode | `flutter_webrtc` (audio, video, data channels on macOS and Android) |
| Message list | `super_sliver_list` (variable-height virtualised list with jump-to-index) |
| Maths rendering | `flutter_math_fork` (LaTeX, both platforms) |
| Images | `Image.memory` with `cacheWidth` and `extended_image` for the viewer; Flutter's in-memory image cache only |
| Video | `video_player`, fed from memory through a loopback stream (11.30); compression through a platform channel (4.4) |
| Voice notes | `record` (capture) and `just_audio` (playback, without `audio_service`, so nothing appears in Now Playing or media controls) |
| Camera and files | `file_selector`, `image_picker` (Android), `camera` (Android), `desktop_drop` (Mac drag in) |
| Android background | `flutter_foreground_task` (service type `remoteMessaging`), `workmanager` fallback, `flutter_local_notifications` (Android only) |
| Updates | `auto_updater` (Sparkle 2 on Mac); Android updater through a platform channel to `PackageInstaller` (19.4) |
| Protobuf | `protobuf` with `protoc_plugin` |
| Tests | `flutter_test`, `integration_test`, `patrol` not used; `fake_async` for timers |

### 4.3 Firebase from Dart (no FlutterFire)
- `lib/sync/auth.dart`: anonymous sign-up with `POST https://identitytoolkit.googleapis.com/v1/accounts:signUp?key=<WEB_API_KEY>` (`returnSecureToken: true`); refresh with `POST https://securetoken.googleapis.com/v1/token?key=<WEB_API_KEY>`; ID token refreshed 5 minutes before its 1-hour expiry; refresh token kept in secure storage.
- `lib/sync/rtdb.dart`: reads and writes `https://<db-name>.asia-southeast1.firebasedatabase.app/<path>.json?auth=<idToken>`; multi-path writes with one `PATCH` whose keys are paths; server time with `{".sv": "timestamp"}`; streams with `Accept: text/event-stream`, following 307 redirects, handling `put`, `patch`, `keep-alive`, `cancel` and `auth_revoked` (reconnect with a fresh token), with backoff 1, 2, 4… up to 30 s plus jitter.
- At most **two streams per device**: its own mailbox `/p/{pid}/m/{uid}` and the small shared node set it needs (cursors, presence, typing, signalling, wipe tombstone) through one stream on `/p/{pid}/e/` (9.2). With 12 devices that is at most 24 of the plan's 100 simultaneous connections.
- `WEB_API_KEY`, project id and database URL come from `app/config/firebase.json` (not secret; 27.3).

### 4.4 Native pieces through platform channels
Where this spec names a native macOS or Android API (for example `NSWindow.sharingType`, `NSPasteboard` concealed types, the Secure Enclave, `FLAG_SECURE`, `setRecentsScreenshotEnabled`, `ClipDescription.EXTRA_IS_SENSITIVE`, `PackageInstaller`, `ACTION_DELETE`, `AVAssetExportSession`, Media3 Transformer, `NSHapticFeedbackManager`, translocation checks, self-removal), Claude Code implements it in Swift in `app/macos/Runner/` or in Kotlin in `app/android/app/src/main/kotlin/`, exposed to Dart through one method channel per area with a neutral name (`rankwise/window`, `rankwise/clip`, `rankwise/keys`, `rankwise/media`, `rankwise/system`). Each channel has a Dart fake for unit tests and an integration test on the real platform. The text field's `enableIMEPersonalizedLearning: false` and `enableSuggestions: false` are set in Dart.

### 4.5 Shared rules
- `shared/vectors/*.json`: test vectors for every crypto step and every envelope format. The same Dart tests run on macOS and on Android (the native crypto backends differ, so both must pass).
- `shared/content/`: Practice content JSON (6.3), the concept map and refreshers (6.11).
- `shared/notifications.json`: disguised notification templates (section 14, Android).
- `shared/firebase/database.rules.json`: the security rules (9.3).
- Message format, ids, ordering, receipts and wipe semantics are one Dart implementation, so they are identical on both platforms.

---

## 5. Design: "Notebook Pop" (final)

You picked Notebook Pop, on the condition that it never compromises on looks. This section is the whole visual system. Nothing in a view is hard-coded: every colour, size, radius, shadow, spring and sound comes from `Design/Tokens.swift`, `Design/Motion.swift` (Mac) and `ui/theme/Tokens.kt`, `ui/theme/Motion.kt` (Android), generated from one source file `shared/design/tokens.json` by `tools/gen_tokens.py`, so both apps and the website can never drift apart.

### 5.0 The idea in one paragraph

Rankwise looks like the best notebook a JEE topper ever kept: warm cream paper with real grain, faint ruled lines, deep ink-blue writing, bright highlighter colours, sticker badges with a white die-cut edge, and chunky keycap buttons you want to press. Illustrations look risograph-printed (the colour fill sits 2 pt off its ink outline). It is playful but disciplined: one accent doing the heavy lifting per screen, generous space, perfect alignment. The Room is the same notebook turned up: a doodled wallpaper, a vivid blue-to-violet gradient for your bubbles, richer motion and more particles. Someone glancing at the screen sees a beautiful study app; the two of you feel the extra care inside.

### 5.1 References studied, and exactly what each one gives us

| Reference | What we take | What we leave |
|---|---|---|
| Duolingo (app and site) | The hard 3D "lip" under buttons: a solid darker-shade offset with no blur, which collapses on press; rounded type; colour carried by illustrations | Uppercase button labels and the green brand (ours are sentence case) |
| 2026 tactile neo-brutalist UI (Gumroad lineage, 2026 trend write-ups) | Ink outlines on stickers and keycaps; press collapses the lip in about 80 ms, then springs back; a tightly constrained palette | Harsh black-on-white, pure-black dark mode, linear "hard cut" transitions |
| MARKS by MathonGo | The bright, confident blue students loved; question filters; big friendly stats | The 2025 muted recolour students called depressing |
| Physics Wallah | Level-up moments, XP, proficiency levels, rolling stat counters | Dense mega-menus |
| iMessage | The typed text becomes the bubble in one continuous motion; typing dots that each scale 0.6 to 1.0 with a 0.2 s stagger | Its plain grey incoming bubbles |
| Telegram for Mac | Patterned chat wallpaper; sky-blue family; Mac-native polish | Its flat greys |
| Apple Design Awards 2026: grug (Delight and Fun), Tide Guide (Visuals and Graphics), Moonlitt (Interaction) | Personality in tiny moments (grug); custom animation inside one cohesive theme (Tide Guide); Liquid Glass kept to the chrome, done properly (Moonlitt) | |
| Apple Notes and warm "paper" themes | A warm paper canvas; dark mode as warm dark paper, never pure black, grain kept | |

Sky Garden and Saffron Editorial are dropped. Nothing in this spec refers to them.

### 5.2 Colour system

All colours below are final. `tools/contrast.py` (run in CI) checks every text and icon pair listed in the "pairs" table of `tokens.json` and fails the build if body text is under 4.5:1 or icons and large text under 3:1. Values in this section already pass; the check stops later drift.

**Paper and ink (light, "Day notebook")**

| Token | Hex | Use |
|---|---|---|
| `paper` | #FFF8EC | Window background, Practice pages |
| `paperSunken` | #F7EEDD | Sidebars, wells, skeletons, disabled keycap faces |
| `card` | #FFFDF8 | Cards, sheets, incoming bubbles |
| `rule` | #E9DCC4 | Ruled lines, 1 pt card borders, dividers |
| `margin` | #FF8A7A at 35% | The red margin line on question pages |
| `ink` | #1B2240 | Main text, outlines (14.7:1 on paper) |
| `inkSoft` | #545B7A | Secondary text, timestamps (6.3:1) |
| `inkFaint` | #8D93AB | Decorative only: placeholder art, disabled glyphs. Never for words that matter |
| `graphite` | #2B3150 | Keycap and sticker outlines |

**Highlighters** (each has five steps: 50 tint, 100 soft fill, 500 base, 700 keycap lip, text variant for words on paper)

| Family | 50 | 100 | 500 | 700 (lip) | Text on paper | Role |
|---|---|---|---|---|---|---|
| `sky` | #EEF5FF | #D6E7FF | #3D8BFF | #1550B8 | #1757C7 | Physics, primary accent |
| `mint` | #E7FAF4 | #C4F2E4 | #19C39C | #0E8E70 | #0A7A5F | Chemistry, correct answers |
| `marigold` | #FFF6E0 | #FFE7AD | #FFB627 | #D18700 | #9A6200 | Maths, streaks |
| `coral` | #FFF0ED | #FFD5CE | #FF6B57 | #D9432F | #B8341F | Alerts, wrong answers, margin |
| `grape` | #F3EFFF | #E0D6FF | #7B5CFF | #4A2DC9 | #5737E0 | Room gradient end, XP |
| `bubblegum` | #FFF0F6 | #FFD3E5 | #FF5FA2 | #D63A7E | #C22D6E | Room hearts and reactions only |

**Label colour rule**: on a keycap or chip face, the label is white when white passes 4.5:1 against the face, otherwise `ink`. Resulting pairs: primary keycap face is `sky` #1F6FEB with white label (4.6:1); mint, marigold, coral, bubblegum and all 100-step faces take `ink` labels (6.9:1, 8.9:1, 5.5:1, 5.5:1, 12.4:1). Never white on mint, marigold, coral or bubblegum.

**Room colours (light)**

| Token | Value | Notes |
|---|---|---|
| `roomBg` | #FFF6E9 | A touch warmer than `paper` |
| `doodle` | `ink` at 6% | Wallpaper line art |
| `bubbleIn` | `card` #FFFDF8, 1 pt `rule` border, shadow 0/1/0 `rule` | Text `ink` |
| `bubbleOut` | Gradient #1F6FEB → #6A46F0, anchored to the window (5.2.1) | Text white: 4.6:1 at the blue end, 5.6:1 at the violet end |
| `tickGrey` | white 72% on outgoing, `inkSoft` on incoming | |
| `tickRead` | #B8F3FF | Icon contrast 3.8:1 to 4.6:1 across the gradient |
| `reactionChip` | `card` with 1 pt `rule`, selected: `sky` 100 face with `sky` 700 outline | |

**Night notebook (dark)**: warm blue-black paper and cream ink, never pure black. Grain and ruled lines stay.

| Token | Hex |
|---|---|
| `paper` | #15192B |
| `paperSunken` | #10131F |
| `card` / `bubbleIn` | #1E2338 / #262C47 |
| `rule` | #2A3050 |
| `ink` / `inkSoft` / `inkFaint` | #F4EDE0 (15:1) / #B4B8CC (8.9:1) / #7E84A0 (4.7:1) |
| `graphite` (outlines) | #0A0D18, darker than paper, so keycaps read as raised blocks |
| Highlighter 500s | sky #6AA6FF, mint #3FD9B4, marigold #FFC85A, coral #FF8A7A, grape #9C85FF, bubblegum #FF85B8 (all 6:1 or better on paper) |
| Keycap lips | the 500 colour mixed 55% with `paperSunken` |
| `bubbleOut` | #2F6BF0 → #7350F2, white text (4.7:1 and 5.1:1) |
| `roomBg` / `doodle` | #141829 / cream at 6% |

Appearance setting: Match system (default), Day, Night. Practice and Room follow the same choice.

#### 5.2.1 The outgoing gradient
Drawn once in window coordinates and masked by bubble shapes (as Messenger and Instagram do), so a bubble near the top is blue and near the bottom violet, and its colour drifts smoothly while scrolling. 2% grain is added on top as dither, which also prevents banding. Test: scroll slowly on a 60 Hz and a 120 Hz display; no banding, no flicker, colour changes continuously.

### 5.3 Texture, paper and print details

- **Grain**: one 256×256 tileable blue-noise PNG made by `tools/make_grain.py` (monochrome, under 20 KB). Day: multiply at 3.5% over `paper`, `paperSunken`, `card`. Night: screen at 4%. Never over text-heavy bubbles except the 2% dither in 5.2.1. Drawn as a cached pattern layer, never per frame. Off when Increase Contrast is on.
- **Ruled lines**: Practice question and formula-sheet pages show horizontal rules every 28 pt in `rule` at 60%, aligned to the body text baseline, plus a 1.5 pt `margin` line 44 pt from the left edge of the question card. Today, Stats and the Room have no rules (the Room has the doodle wallpaper).
- **Cards**: radius 16, 1 pt `rule` border, two shadows: 0/1/0 `rule` (paper edge) and 0/8/24 `ink` at 6% (lift). Night: border only, no lift shadow.
- **Stickers** (chapter badges, achievement badges, the streak flame): 2.5 pt white die-cut border, 1.5 pt `graphite` outline outside it, shadow 0/2/0 `ink` at 12%, rotated by a fixed −3° to +3° per sticker (seeded by its ID, so it never jitters between launches).
- **Tape**: a semi-transparent washi strip (`marigold` 100 at 70%, torn ends as a vector mask) holding the featured card on Today. One tape strip per screen at most.
- **Highlighter swipe**: behind an active sidebar item, the current chapter title and the "today" date: a 500-colour stroke at 35%, slightly skewed (−2°), 70% of the text height, offset 2 pt down. It draws in from left to right (0.28 s) when the item becomes active.
- **Stamps**: confirmations (mock submitted, photo uploaded, recovery phrase saved) show an ink-stamp mark: a round badge that lands at scale 1.3 → 1 and rotation −8° → −3°, with a tiny ink-splash ring.
- **Restraint rules**: one accent colour dominant per screen; at most one tape, one cluster of stickers and one handwritten note per screen; no gradients in Practice except the confetti; no glass on content.

### 5.4 Typography

| Role | Mac | Android | Website |
|---|---|---|---|
| Display, titles, numbers | SF Pro Rounded (system) | Nunito (OFL, bundled) | Nunito (self-hosted woff2) |
| Body and UI | SF Pro Text (system) | Inter (OFL, bundled) | Inter (self-hosted) |
| Handwritten margin notes | Kalam (OFL, Indian Type Foundry, bundled) | Kalam | Kalam |
| Code and formulas inline | SF Mono | JetBrains Mono (OFL) | JetBrains Mono |
| Maths | SwiftMath (LaTeX) | KaTeX in a light WebView-free renderer (`ratex` port) or JLaTeXMath | KaTeX |

Scale (Mac points; Android sp; web px):

| Token | Size / weight | Line height | Tracking | Use |
|---|---|---|---|---|
| `display` | 34 heavy rounded | 40 | −0.5 | Streak, score, hero numbers |
| `title1` | 24 bold rounded | 30 | −0.3 | Screen titles |
| `title2` | 18 semibold rounded | 24 | −0.1 | Section headers, Room header name |
| `body` | 14.5 regular | 20 | 0 | Messages, question text |
| `bodyEmph` | 14.5 semibold | 20 | 0 | |
| `keycap` | 15 bold rounded | 18 | +0.2 | Button labels, sentence case |
| `callout` | 13 regular | 18 | 0 | Quoted reply, secondary text |
| `caption` | 11.5 medium | 14 | +0.2 | Timestamps, ticks row, tags |
| `note` | 17 Kalam regular | 22 | 0 | Margin notes, one per screen at most |

All changing numbers are monospaced-digit and roll digit by digit (`.contentTransition(.numericText())`; Android `AnimatedContent` per digit; web: CSS transform per digit). Room text size (13 / 14.5 / 16 / 18) scales the whole table. Every screen is checked at the largest size.

### 5.5 Icons and illustration

- **Icons**: SF Symbols (Mac) and Material Symbols Rounded (Android and web), semibold, one size per context (17 in toolbars, 15 in rows). The selected or active icon gets the highlighter swipe behind it (5.3). Tick glyphs, the reply arrow and the keycap send arrow are custom vector paths, pixel-aligned at 1x and 2x.
- **Illustrations**: flat vector, 2 pt `ink` outline with round caps, fills from the highlighter 100 and 500 steps, fill offset 2 pt down-right from the outline (the risograph misregistration that makes the style recognisable), grain on top. Subjects: beakers, prisms, comets, protractors, pencils, paper planes, a sleepy moon for night reminders. No mascot. 14 illustrations ship: 6 empty states, 4 milestones, 2 errors, onboarding, closed state.
- **App icon**: a cream squircle with a sky keycap carrying a white rounded "R", a marigold highlighter swipe under it, grain and one small sticker star. Android adaptive icon with a separate monochrome layer for themed icons. Looks like a study app in a Dock full of study apps.

### 5.6 Keycap buttons: exact construction

Every primary and secondary action is a keycap. Layers, bottom to top:

1. **Contact shadow** (Day only): 0/6/12 `ink` at 10%, under the lip.
2. **Lip**: same shape as the face, filled with the 700 step, offset down by the lip height.
3. **Face**: the 500 face (primary uses #1F6FEB), with a vertical sheen: +4% lightness at the top fading to 0 at 60% height.
4. **Top highlight**: a 1 pt inner line along the top edge, white at 35% (Day) or 18% (Night).
5. **Outline**: 1.5 pt `graphite` around the union of face and lip (primary and secondary keycaps; ghost buttons have none).
6. **Label**: `keycap` type, colour by the label rule in 5.2, optical centre nudged up 0.5 pt.

| Size | Height (face) | Lip | Radius | Horizontal padding | Use |
|---|---|---|---|---|---|
| L | 52 | 4 | 16 | 24 | Start mock, Download, Submit |
| M | 40 | 3 | 12 | 16 | Most buttons, send button |
| S | 30 | 2 | 10 | 12 | Chips, speed toggle, filters |

States:

| State | Face | Lip visible | Scale | Motion |
|---|---|---|---|---|
| Rest | 500 | full | 1 | |
| Hover (Mac pointer) | +4% lightness | full | 1 | 0.12 s ease-out |
| Pressed | 500 −3% lightness | 1 pt | 0.98 | `press`: face moves down by lip−1 in 0.08 s |
| Hard press (held over 0.35 s, or Force Click stage 2) | same | 0 | 0.95 x, 0.97 y (squash) | 0.12 s |
| Release | back to rest | full | overshoot to 1.03, then 1 | `release` spring: face overshoots 1.5 pt upward, squash-and-stretch settles |
| Disabled | `paperSunken`, label `inkFaint` | `rule`, 2 pt | 1 | none, no outline |
| Loading | label replaced by three dots that bounce (as typing dots) | full | 1 | |
| Focus (keyboard) | | | | 3 pt ring, `sky` 500 at 50%, 2 pt outside the outline |

Release after a hard press uses bounce 0.55 instead of 0.45: the harder you press, the bigger the wobble. Android: the same values via `Modifier.keycap()`; web: CSS `transform` plus `box-shadow` lip (`0 4px 0 0 <700>`), `:active` moves 3 px and shrinks the lip to 1 px.

### 5.7 Motion system

Mac: SwiftUI `.spring(duration:bounce:)` and `CASpringAnimation` from the same values. Android: `spring(dampingRatio, stiffness)` with stiffness = (2π / duration)² and dampingRatio = 1 − bounce, converted in `Motion.kt`. Web: CSS `linear()` easing curves generated from the same springs by `gen_tokens.py`. Never linear easing for movement; the only linear motion in the product is a progress bar that represents time (voice-note playhead, mock timer).

| Token | Duration s, bounce | Use |
|---|---|---|
| `press` | 0.08, 0 | Keycap face down, bubbles and cards scale 0.98 |
| `release` | 0.42, 0.45 | Keycap wobble back |
| `releaseHard` | 0.48, 0.55 | After a hard press |
| `send` | 0.38, 0.22 | Text becomes the outgoing bubble |
| `sendQuick` | 0.28, 0.18 | A second send within 300 ms |
| `receive` | 0.34, 0.15 | Incoming bubble arrives |
| `reactionPop` | 0.42, 0.55 | Reaction chips, reply-arrow pop, stamps |
| `menuOpen` / `menuClose` | 0.28, 0.18 / 0.18, 0 | Menus, reaction bar; close faster than open |
| `sheet` | 0.45, 0.12 | Sheets, photo viewer |
| `swipeReturn` | 0.30, 0.25 | Reply swipe snapping back |
| `layout` | 0.30, 0 | Size changes; content never jumps |
| `scrollToTarget` | 0.50, 0 | Jump to a quoted message |
| `stagger` | 30 ms per item, max 5 | Bursts of incoming messages, list appear |
| `confetti` | 1.2 total | Practice wins only: 40 pieces in the subject colour |
| `fade` | 0.15 ease-out | Replaces all movement under Reduce Motion |

Rules: every animation is interruptible and continues from its current value and velocity; things appear slower than they leave; nothing animates for more than 0.5 s except celebration bursts; Reduce Motion (Mac) and Remove animations (Android, `prefers-reduced-motion` on the web) swap movement for `fade` and remove particles. Practice bounce never exceeds 0.45; the Room may go to 0.55.

### 5.8 Micro-interactions in the Room (exact)

**Send**
1. Return or the send keycap: keycap `press` then `release`.
2. The text in the composer becomes the bubble: the same text layout moves from the composer's text frame to its place in the list on `send`; the bubble background grows out of the composer text rect (radius 10 → 20) while the gradient fades in over 0.18 s; the composer clears in the same frame. The list scrolls by the new bubble's height on the same spring, so everything moves as one piece. Never two copies of the text on screen.
3. 0.12 s after landing, a small clock glyph appears in the ticks row and turns slowly (one turn per 2 s) while pending.
4. Sent (relay accepted): the clock morphs into one tick, its stroke drawing on in 0.18 s.
5. Delivered: a second tick slides in from 6 pt left on a 0.2 s spring.
6. Read: both ticks tween from `tickGrey` to `tickRead` in 0.25 s with one shimmer sweep (a 40% white band moving across the ticks in 0.35 s). Only the newest read message shimmers; older ones change colour silently.
7. Android: `CONFIRM` haptic on send. Sound (optional): a soft 80 ms "pop" at −26 LUFS.

**Receive**: y +10 → 0, opacity 0 → 1, scale 0.96 → 1 on `receive`; bursts stagger 30 ms. If you are scrolled up, nothing moves; the jump button's counter rolls up and the button gives one 4 pt hop.

**Typing dots**: a mini incoming bubble 44 × 28 pt; three 6 pt dots in `inkSoft`; each dot scales 0.6 → 1.0 → 0.6, opacity 0.4 → 1 → 0.4 and rises 2 pt, sine ease, 1.2 s loop, 0.2 s stagger. It appears from its bottom-left corner on `receive` (scale 0.5 → 1). When her message arrives, the typing bubble itself grows into the message bubble (same view, size spring), so it never pops out and back in. Hidden after 6 s without a typing signal. Recording a voice note shows five bouncing waveform bars instead of dots.

**Reactions**: long-press, right-click or Force Click: the bubble squishes to 0.96, the reaction bar grows from the bubble's top edge on `menuOpen` (scale 0.6 → 1 from the anchor), emojis rise 6 pt with an 18 ms stagger. On Mac, hovering an emoji magnifies it to 1.35 with neighbours at 1.1 (Dock-style falloff, spring 0.25 / 0.4). Choosing one: the emoji flies in an arc from the bar to its chip (0.42 s), the chip pops 0 → 1.15 → 1. Per emoji: ❤️ bursts 8 `bubblegum` particles (0.5 s); 👍 tilts −12° → 0 with a wobble; 😂 shakes ±4° three times in 0.35 s; 😮 scales 1.25 and back; 🔥 flickers twice. Removing a reaction: chip scales to 0 in 0.16 s. Double-click (Mac) or double-tap (Android) a bubble adds ❤️ with the same flight.

**Reply swipe**: drag any bubble right (two-finger horizontal scroll on a Mac trackpad, finger on Android). The bubble follows at 0.55× until 56 pt, then 0.2× up to 80 pt (rubber band). A reply arrow fades and scales in with progress; at 56 pt it pops (`reactionPop`) with a haptic (`.alignment` on Mac, `CLOCK_TICK` on Android). On release past the threshold, the bubble returns on `swipeReturn`, the reply bar slides up above the composer on `layout` showing the quoted snippet with a `sky` left rule, and the original bubble glows `sky` at 12% for 0.6 s. Below the threshold, it just returns.

**Voice notes**
- Recording: hold the mic keycap (or click once on Mac to lock). Live waveform bars 3 pt wide, 2 pt gap, radius 1.5, heights from RMS at 30 Hz smoothed by 0.6, scrolling in from the right. Slide left to cancel (a bin appears, lid opens when crossed), slide up to lock (a padlock clicks shut).
- In the bubble: 48 bars normalised to the loudest; played part at full text colour, unplayed at 45%; drag across the bars to scrub; the playhead fill is linear in time (the one allowed linear motion). Play and pause morph into each other (path morph, 0.2 s). Speed chip is an S keycap cycling 1×, 1.5×, 2×.
- On send, the bars rise from zero left to right with an 8 ms stagger (0.4 s total).

**Edit**: text crossfades in 0.15 s while the bubble's size follows `layout`; "edited" fades in beside the time.
**Unsend**: the bubble shrinks to 0.9 and fades in 0.22 s, the gap closes on `layout`, and the "message removed" placeholder fades in.
**Pin**: a pin drops onto the bubble's corner (spring 0.3 / 0.35); the pinned strip slides down under the header.
**Photos and files**: the thumbnail lands like a sent bubble; an upload ring (`sky` 2.5 pt stroke) runs around it; on completion an ink stamp with a tick lands on its corner and fades after 0.8 s. Incoming photos blur up from a 24 px preview.
**Presence and header**: the subtitle ("online", "here", "typing…", "last seen 10:42") crossfades with a 6 pt vertical slide in 0.2 s; the mint presence dot pulses once (1 → 1.4 → 1, 0.4 s) when it turns on.
**Unread divider**: a hand-ruled `coral` line with a small sticker label "3 new"; it fades away 2 s after you reach the bottom.
**Date chip**: floats at the top while scrolling, fades out 1.2 s after scrolling stops.
**Jump to latest**: an M keycap with the unread count; appears and leaves on `jumpButton` (0.30, 0.30).

### 5.9 Empty, loading and error states

| State | Design |
|---|---|
| Room, first open after pairing | Two paper planes looping around each other (illustration with a gentle 6 s loop) and one line: "This page is just for the two of you." |
| Room search, no results | Magnifier over an open notebook: "Nothing matches "word". Try fewer words." |
| Practice, no attempts yet | The diagnostic invitation card (6.5) with a comet illustration |
| Loading anywhere | Skeleton in the exact final layout, `paperSunken` shapes with a shimmer band (`card` at 40%, 20° angle, 1.4 s); Room skeleton alternates bubble shapes left and right |
| Connecting | Header subtitle "connecting…" with a pencil scribble that draws and erases in a 1.6 s loop |
| Offline | A Kalam margin note in `coral` text: "offline, will send when you're back"; pending messages keep their turning clocks |
| Saver mode (9.8) | A marigold sticker in Room settings and a one-line note; no nagging banners |
| Error | Coral sticker with "!" plus one line saying what happened and what to do, and a keycap to retry |
| Closed state after a wipe | Practice only; no trace of any of the above |

### 5.10 How the Room goes further than Practice (while staying one product)

Shared: paper, grain, ink, radii, type, keycaps, stickers, outlines, springs. Room only: the doodle wallpaper (formulas, paper planes, stars, tiny hearts hidden among atoms; one 512 pt vector tile cached once), the gradient bubbles, `bubblegum` reactions, bounce up to 0.55, particle effects, a hand-drawn underline under her name in the header, and a floating composer that sits on the wallpaper like a sticky note (card, radius 22, 1 pt `rule` border, lift shadow) with an M keycap send button whose face is the bubble gradient and whose lip is `grape` 700. Liquid Glass (macOS 26) only on the toolbar, sidebar, menus and the jump button; never on bubbles or content; with Reduce Transparency it becomes solid `card`.

### 5.11 Sound and haptics

- Sounds (optional, on by default only in the Room while the window is focused, all under 120 ms, −26 LUFS): send "pop", receive "pencil tap", reaction "bloop", Practice correct-answer chime and a soft paper-flip when finishing a set. Off in Focus modes and when the system is muted.
- Mac haptics stay rare: `.alignment` when a reply swipe crosses its threshold, `.levelChange` on Force Click stage 2, nothing else.
- Android: `CONFIRM` on send, `CLOCK_TICK` at the reply threshold, `LONG_PRESS` opening reactions, `REJECT` on a wrong PIN shake. Never vibrate for incoming messages beyond what the disguised notification does.
- Drive animation from the display link (`NSView.displayLink`; Choreographer). 120 Hz where available, 60 Hz on the MacBook Neo. Never assume a frame rate.

### 5.12 Quality bar: checklist Claude Code must pass before calling any screen done

1. No default system blue, grey cards, stock placeholder icons, or default Android fonts.
2. Grain present on paper surfaces; ruled lines on Practice question pages; nothing flat grey.
3. Numbers on a monospaced-digit grid; nothing shifts when values change; every changing number rolls.
4. Every list has an illustrated empty state and one helpful line; loading is a skeleton in the final layout, never a centred spinner.
5. Every pressable element has press and release motion; every keycap has all states in 5.6.
6. Text never clips; long names truncate in the middle; LaTeX renders properly.
7. Copy is specific ("3 of 12 done in Rotational Motion", never "Progress: 25%").
8. Everything on the 4 pt grid (debug overlay toggle to check); icons share the text baseline.
9. Contrast check passes (`tools/contrast.py`); focus rings visible.
10. Checked in Day, Night, largest text, Reduce Motion, Increase Contrast (outlines 2 pt, grain off) and Reduce Transparency.
11. Error messages say what happened and what to do, in one line.
12. Window remembers size and position; sidebar width persists.
13. **Design sheet**: a hidden debug screen (Practice > Settings > About, tap the version 7 times, debug builds only) shows every token, keycap in every state, bubble in every state and each micro-interaction on a loop. Claude Code exports screenshots of it in Day and Night to `docs/review/` at the end of phase 1 and phase 6 (section 27), and snapshot tests compare against them so later changes can't quietly break the look.

### 5.13 Spacing and radii

Spacing: 4 pt base; allowed 2, 4, 8, 12, 16, 20, 24, 32, 40, 56. Radii: `xs 6` (tags), `sm 10` (inputs, S keycaps), `md 16` (cards, L keycaps), `lg 20` (bubbles, sheets), `composer 22`, `xl 28` (hero cards), `pill`. Continuous (squircle) corners everywhere.

### 5.14 States every screen must design

Empty, loading (skeleton), partial, error (with retry), offline; and in the Room: locked, connecting, saver mode (9.8).

---

## 6. Practice: a real JEE Main / BITSAT practice app

**Protects against:** someone opening the app and using it for ten minutes. It must be a genuinely useful study app, not a mock-up.

### 6.1 Identity
- Name: **Rankwise**. Tagline in About: "JEE Main & BITSAT practice, chapter by chapter." Version 1.4.2 at first build (a first version "1.0" looks suspicious).
- Icon: a rounded square in sky blue with a white upward zig-zag line ending in a marigold star (a rank going up). Made in Icon Composer on Mac (macOS 26 layered icon); adaptive icon on Android.
- Bundle id `in.rankwise.practice`; Android package `in.rankwise.practice`.
- About screen: credits "Questions written for Rankwise; previous-year questions from papers published by the National Testing Agency", a privacy line "Your progress stays on your devices. Sync uses Google Firebase.", licences list.

### 6.2 Structure
Sidebar (Mac) / bottom tabs (Android): **Today**, **Chapters**, **Formula Sheets**, **Practice**, **Tests**, **Bookmarks**, **Stats**, plus Settings.
- **Today**: streak flame with day count, daily goal ring (questions solved / goal), "Continue: Rotational Motion · 4 left", today's daily practice set (8 questions mixed), revision due list (spaced repetition).
- **Chapters**: Physics, Chemistry, Maths per the official JEE Main 2026 syllabus (NTA), each chapter with a proficiency level (Beginner, Building, Strong, Exam-ready) computed from accuracy and speed (Physics Wallah style), topic list, questions solved, accuracy.
- **Formula Sheets**: one per chapter, LaTeX rendered (SwiftMath on Mac, `ru.noties:jlatexmath-android` on Android), searchable, printable to PDF.
- **Practice**: filters for subject, chapter, difficulty, type (single correct, numerical), unattempted only, PYQ year (MARKS-style filters students praised). Question screen with timer, options, numerical answer field, Check, solution with steps, bookmark, "Add a note" (text, voice memo, or a photo of handwritten work).
- **Tests**: JEE Main CBT layout (question palette with NTA status colours: not visited, not answered, answered, marked for review, answered and marked), 3 h timer, section-wise; BITSAT layout (130 questions, 3 h, bonus 12 when finished early). Result screen with score, accuracy, time per question, rank estimate.
- **Bookmarks**, **Stats** (daily heatmap, accuracy by chapter, time spent, weak topics), **Settings** (daily goal, reminder time, sync, appearance, offline packs, About).

### 6.3 Syllabus (JEE Main 2026, as published by NTA; Claude Code re-checks the NTA information bulletin on build day)

**Physics (20 units)**: Units and Measurements; Kinematics; Laws of Motion; Work, Energy and Power; Rotational Motion; Gravitation; Properties of Solids and Liquids; Thermodynamics; Kinetic Theory of Gases; Oscillations and Waves; Electrostatics; Current Electricity; Magnetic Effects of Current and Magnetism; Electromagnetic Induction and Alternating Currents; Electromagnetic Waves; Optics; Dual Nature of Matter and Radiation; Atoms and Nuclei; Electronic Devices; Experimental Skills.

**Chemistry (20 units)**: Physical: Some Basic Concepts in Chemistry; Atomic Structure; Chemical Bonding and Molecular Structure; Chemical Thermodynamics; Solutions; Equilibrium; Redox Reactions and Electrochemistry; Chemical Kinetics. Inorganic: Classification of Elements and Periodicity; p-Block Elements; d- and f-Block Elements; Coordination Compounds. Organic: Purification and Characterisation of Organic Compounds; Some Basic Principles of Organic Chemistry; Hydrocarbons; Organic Compounds Containing Halogens; Organic Compounds Containing Oxygen; Organic Compounds Containing Nitrogen; Biomolecules; Principles Related to Practical Chemistry.

**Mathematics (14 units)**: Sets, Relations and Functions; Complex Numbers and Quadratic Equations; Matrices and Determinants; Permutations and Combinations; Binomial Theorem; Sequences and Series; Limit, Continuity and Differentiability; Integral Calculus; Differential Equations; Coordinate Geometry; Three Dimensional Geometry; Vector Algebra; Statistics and Probability; Trigonometry.

Each unit has topics (from the syllabus text), a formula sheet, questions, proficiency and a revision queue. BITSAT mode adds English Proficiency and Logical Reasoning as two extra sections (40 + 25 original questions).

### 6.4 Question bank (where it comes from, how many)

Sources, all with the source shown on every question:
1. **Previous-year JEE Main questions** from the question papers and final answer keys NTA publishes (2024, 2025, 2026 sessions). Answers taken from NTA's final keys, including dropped or bonus questions marked as such.
2. **Previous-year JEE Advanced questions** from the official papers and answer keys published each year on the JEE Advanced website (2023 to 2025).
3. **Original Rankwise questions** written by Claude Code per topic, NCERT-level to JEE Main level, each with a step-by-step solution. No text copied from coaching institute material or from NCERT Exemplar (used only to check topic coverage).

Bundled in the first build (fits the one-day scope):
- **1,000 questions**: about 600 previous-year JEE Main questions without diagrams (2025 and 2026 shifts), 100 JEE Advanced, 300 originals (at least 5 per unit). Questions that need a figure are skipped in v1 unless the figure can be drawn as SVG from the text.
- Import pipeline: `tools/import_pyq.py` turns the official PDFs into JSON with LaTeX (text extraction, then Claude Code cleans each question), and `tools/verify_questions.py` (sympy) recomputes every numerical answer and checks every option key against NTA's key. Any mismatch fails the build.
- **Formula sheets** for all 54 units, written original.
- **4 full mock tests**: 3 JEE Main (75 questions: per subject 20 single-correct + 5 numerical, +4/−1 marking, 180 minutes) and 1 BITSAT (130 questions, +3/−1, 180 minutes), assembled from the bank with balanced chapter weightage.

Added later through updates (section 19): 2023–2024 shifts, questions with figures, more Advanced years, video solution packs.

### 6.5 First launch that doesn't look empty (and stays honest)
- A fresh install opens on **Today** with a 15-minute diagnostic test (15 questions, 5 per subject), a study plan built from it, the full chapter list, formula sheets and the daily set. There is plenty to do on minute one.
- Progress, streaks, proficiency and weak-topic analytics are computed only from real attempts; no made-up history is seeded, because invented numbers fall apart the first time someone compares them with dates in Stats. Sync brings real progress from your other devices.

### 6.6 Analytics that build from real use
- Proficiency per chapter: accuracy weighted by difficulty over the last 30 attempts, plus speed against the chapter's average time.
- Weak topics: lowest proficiency with at least 5 attempts; shown as "Fix next" cards with a 10-question set.
- Mock analysis: score, percentile estimate from NTA's published 2025 score-to-percentile data, time per question, accuracy by subject, questions attempted vs left.
- Heatmap of daily questions solved (GitHub-style) in the subject colours.

### 6.7 Progress, streaks, reminders
- Streak counts a day when at least 5 questions are solved. Freeze tokens: 1 per week.
- Spaced repetition (SM-2) schedules revision of wrong and bookmarked questions.
- Study reminder at the time the user picks (default 7:00 pm): "Daily practice set ready: 8 questions". These are real and keep coming even if the Room is never used.

### 6.8 Sync (the cover story for Firebase)
- Settings > Sync: "Sync progress across your devices". Uses the same Firebase project under `/u/{uid}/progress` (streak, solved ids, bookmarks). This is why network traffic to Firebase, a Firebase sign-in in the Keychain and "Rankwise Sync" entries are normal.
- First launch shows "Set up sync?" with Skip. Pairing the Room later also turns sync on silently.

### 6.9 Offline packs (explains storage size)
- Settings > Offline packs: "Physics video solutions (1.8 GB)", "Chemistry (1.5 GB)", "Maths (1.6 GB)". These are real downloadable packs of solution animations and diagrams rendered locally by the app from the content (Claude Code generates them as videos at first download: one short animated step-by-step per hard question). Their size covers the Room's storage on the "Storage" screens of macOS and Android.

### 6.10 Normal Mac and Android behaviour
- Mac: full menu bar (File: New Practice Set ⌘N, Start Test; View: sidebar, text size; Window; Help opens an in-app help page). Window state restored. Practice works offline.
- Android: standard back gestures, edge-to-edge, Material You off (our own colours), notification channel "Study reminders".

---

## 7. Hidden entry, lock, quick hide, PINs

### 7.1 Entry (the only way in)
**Protects against:** someone poking around and finding a hidden door.
- Open any numerical-answer question. Type the Room PIN as the answer and press ⌥Return (Mac) or long-press Check for 1 s (Android).
- A wrong PIN behaves exactly like a wrong answer (same animation, same timing within 5 ms, it counts in Stats like any wrong attempt).
- Wrong-PIN limit: the sixth wrong PIN in a row erases everything (7.2a). Ordinary answers submitted with plain Return or a normal tap on Check are never PIN attempts and never count.
- There is no menu item, setting, gesture, URL scheme, debug flag or log line that mentions the Room.
- **Test**: grep the built binary's strings and the APK's dex strings for "room", "chat", "message", "partner", "girlfriend", "secret", "hidden": none in user-visible strings or class names (obfuscate Android with R8; Swift type names use neutral names like `SessionStore`, `Thread`, `Entry`).

### 7.2 PINs
- **Room PIN**: 6 to 10 digits, one per person, the same on all of that person's devices.
- **Decoy PIN**: (changed 15 Dec, Kira) opens a believable study notebook ("Doubt notes" with a log of study doubts and answers, no connection, no key) exactly the way the real PIN opens the notes, so whoever watches sees the same thing happen. Neither counts as a wrong attempt nor resets the counter. It can be added or changed from inside the notes (box > PIN) with the real PIN to confirm.
- **Wipe PIN** (also called the duress PIN): an optional third PIN that either person can set for themselves in Room settings > PINs. It must differ from that person's Room PIN and decoy PIN in at least 2 digits (so a typo of the real PIN can't trigger it). Typed through the entry gesture on any of that person's devices, it marks the answer correct with the normal animation, stays in Practice with no visible change, and silently runs the full panic wipe on all 12 devices (17). The PIN settings are synced to that person's own devices inside the encrypted Room data.
- Forgotten PIN: section 17A.3. Don't guess: the wrong-PIN limit applies.

### 7.2a Wrong-PIN limit (auto-wipe)
**Protects against:** someone who knows or stumbles on the entry gesture and tries to guess the PIN.
- **What counts**: every submission through the entry gesture (⌥Return on Mac, long-press Check on Android) whose value is not that device's Room PIN, decoy PIN or wipe PIN, whatever its length. Normal answers never count.
- **Limit**: the counter starts at 0 and goes up by one per wrong attempt, with no time window, until a correct Room PIN resets it to 0. The **sixth** wrong attempt in a row runs the full panic wipe on all 12 devices, exactly like the wipe PIN.
- **Per device**: each device keeps its own counter; reaching the limit on any one device wipes everything for both of you.
- **No hint, ever**: a wrong PIN looks and times exactly like a wrong answer (7.1); there is no warning, no "attempts left", no delay that grows, no difference on the fifth try. After a correct unlock, the Room shows its owner one line if the counter was above 0: "2 wrong PIN attempts on this Mac since your last unlock", so you learn that someone tried, and nobody else sees anything.
- **Stored so it can't be dodged**: the counter is incremented and saved **before** the PIN is checked (so quitting the app or pulling the plug mid-check doesn't skip it). Mac: a Keychain item under the neutral "Rankwise Settings" label (Keychain items outlive deleting and reinstalling the app) plus a copy in the Practice settings file; the app always uses the higher of the two. Android: encrypted app storage tied to a Keystore key; uninstalling the app destroys the Keystore keys and with them the whole local Room, so a reinstall resets nothing that still exists. Every change to the counter is MAC-signed with a device key, and a counter that fails its check counts as the limit reached.
- **After the wipe**: identical to 17.4. The entry gesture is dead on that device and on every other device, Practice keeps all its real progress, streaks and history, and nothing looks different.
- Both people agree to this rule on the pairing consent screen (10.1 step 4).
- **Tests**: (1) five wrong attempts, then the correct PIN: Room opens and shows "5 wrong PIN attempts…", counter back to 0. (2) Six wrong attempts: on the sixth, the normal wrong-answer animation plays, the wipe runs on all linked test devices within 5 s of them being online, Practice stats are unchanged, and the gesture no longer works anywhere. (3) Three wrong attempts, force-quit, relaunch, three more: wipe triggers (counter survived). (4) Mac: three wrong, delete and reinstall the app, three more: wipe triggers. (5) Timing: wrong attempts 1 and 6 take the same time to show their result within 5 ms. (6) Ordinary Return submissions of wrong answers 50 times: counter stays 0.
- PIN never stored; it derives the key-wrapping key with Argon2id (64 MB, 3 iterations, 1 lane) mixed with a device-bound key (Secure Enclave on Mac, Keystore on Android).

### 7.3 Auto-lock
**Protects against:** you walk away and forget the chat is open.
- Locks after 2 minutes without input (setting: 1, 2 or 5 min), and instantly on: sleep, lid close, screen lock, screen saver, fast user switch, display off, app hidden (⌘H), and on Android when the app leaves the foreground.
- Locked means: keys dropped from memory (zeroed), message views and image caches destroyed, window shows the last Practice screen.

### 7.4 Quick hide
**Protects against:** someone walks in; one key and the chat is gone, leaving a JEE question on screen.
- Mac: Esc twice within 0.4 s, or ⌘. (period), or clicking the small "timer" icon in the Room header. Android: volume-down twice within 0.5 s while the Room is open, or leaving the app.
- Under 100 ms (measured): Room view removed and replaced by the Practice question it was entered from, with the timer running, as if you were mid-question. Room is locked at the same time.
- Mac: also on window losing focus when "Hide when I switch apps" is on (default on).
- Panic switch (15 Dec, Kira): Esc Esc, ⌘., Android volume-down twice or a shake (three hard jolts within 0.7 s), and on the Mac the moment the screen is shared (macOS Screen Sharing, a mirrored display, Zoom's share helper, or a "sharing your screen" window title) all drop to Practice and lock. After a panic drop, Shift+Z needs the PIN again.
- **Test**: UI test measures time from key event to first frame without Room content: under 100 ms on the MacBook Neo.

### 7.5 Room settings live only inside the Room
Everything about the Room (PINs, notifications style, devices, wipe) is set inside the Room. Practice Settings has no trace.

---

## 8. Encryption (final)

### 8.1 Keys per device
- Identity: Ed25519 signing key per device. Agreement: X25519 static key per device.
- **Person root**: each person has a root Ed25519 key derived from their 12-word recovery phrase (BIP-39 word list, 128 bits, HKDF to a seed). The root signs each of that person's device certificates. The phrase is shown once at pairing; it is how a dead device is replaced (section 17A).
- Device certificate: {deviceId, person, platform, signing public key, X25519 public key, created} signed by the person root.

### 8.2 Sessions between devices
- For each ordered pair of devices (sender A, recipient B): root key = HKDF(X25519(A_static, B_static), "rankwise-pair-v1" || pid).
- Every 24 hours each device publishes a signed X25519 **day key**. The pair root is re-keyed daily: newRoot = HKDF(oldRoot || X25519(A_day, B_day)). Old day private keys are deleted 48 hours after rotation. This limits damage if a device's keys ever leak.
- Within a day, a symmetric chain per direction: messageKey_n = HMAC(chain_n, 0x01), chain_{n+1} = HMAC(chain_n, 0x02); used keys deleted immediately. Skipped keys kept up to 2,000 for 7 days.
- Each bundle is encrypted with ChaCha20-Poly1305; associated data = pid | sender device | recipient device | sequence.

### 8.3 Messages, bundles, media
- A message is a compact binary record (protobuf via `swift-protobuf` and `protobuf-kotlin-lite`): id (16 bytes, ULID), sender device, sender sequence, type, body, reply-to, timestamps, flags.
- Messages sent within 120 ms are grouped into one **bundle** per recipient device, compressed (zstd level 3), padded to a multiple of 64 bytes, encrypted once per recipient device.
- Media: encrypted once with a random 32-byte key (ChaCha20-Poly1305 in 64 KB chunks); the key and hash travel inside the message.
- Wipe commands, device certificates, day keys and unlink notices are signed with Ed25519 and verified before use.

### 8.4 Safety code
- 4 emojis + 12 digits derived from both person roots. Shown at pairing; both screens must match. Changes only if a person root changes, which shows a system notice in the chat.

### 8.5 Test
- `shared/vectors/` contains vectors for phrase → root, certificate signing, pair root, day re-key, chain steps, bundle encryption and decryption, media chunks. Mac and Android tests both pass all vectors.

---

## 9. Backend: Firebase Realtime Database on the free plan (final)

### 9.1 Project
- One Firebase project named **Rankwise Sync**, in a separate Google account used only for it (section 21). Products enabled: Authentication (Anonymous only) and Realtime Database (region asia-southeast1, Singapore, the closest to India). Nothing else.
- Each device signs in anonymously once; the anonymous uid is the device's server identity.
- Firebase disk persistence off; SDK logging set to minimum; no Analytics.

### 9.2 Data layout (keys kept short to save bandwidth)

```
/u/{uid}/progress            Practice sync (streak, solved ids, bookmarks)
/p/{pid}/k/{uid}             signed device certificate (base64)
/p/{pid}/d/{uid}             signed day key (base64), replaced daily
/p/{pid}/m/{uid}/{pushId}    mailbox for device uid: {b: bundle base64, t: server time}
/p/{pid}/c/{uid}             receipt cursors written by device uid: {snd: {senderDev: {d: seq, r: seq}}}
/p/{pid}/o/{uid}             presence: {s: 0..3, t: server time}
/p/{pid}/y/{uid}             typing heartbeat: server time
/p/{pid}/s/{uid}/{pushId}    WebRTC signalling for device uid (encrypted)
/p/{pid}/f/{blobId}/{n}      media chunks for the relay (encrypted, 256 KB each before base64)
/w/{pid}                     signed wipe command (tombstone)
/i/{inviteId}                pairing and linking invites, 10-minute expiry
```

- `pid` is a random 128-bit id for the pair, `uid` the device's anonymous uid. No names anywhere.

### 9.3 Security rules (in `shared/firebase/database.rules.json`)
- Default deny. A device may read or write under `/p/{pid}` only if `/p/{pid}/k/{auth.uid}` exists.
- `/p/{pid}/k/{uid}` can be created only by `auth.uid == uid` and only while a valid unexpired invite for this `pid` exists (`/i/{inviteId}` with matching pid); after that it is immutable except deletion by its owner or by a wipe.
- Mailbox `/p/{pid}/m/{uid}`: any member may add a child (no overwrite, `!data.exists()`); only the owner may read or delete. `b` must be a string under 1,000,000 characters.
- Cursors, presence, typing, day key: only the owner device writes its own node; members read.
- `/w/{pid}`: any member may write once (`!data.exists()`); any authenticated user may read (so a device removed from `k` still learns of the wipe).
- Maximum 12 children in `/p/{pid}/k` (validated with a counter node `/p/{pid}/n` updated in the same multi-path write).
- **Test**: the Firebase Emulator Suite rules tests in `shared/firebase/tests/` (Node, `@firebase/rules-unit-testing`) cover every rule, including a stranger device being denied everything.

### 9.4 Delivery
- Sending: one multi-path `updateChildValues` per bundle writes the bundle into every recipient device's mailbox (partner's devices and the sender's own other devices). Recipient devices that have not been online for 24 hours are skipped; they catch up from another device by peer sync (9.7).
- Receiving: each device listens only on its own mailbox with `queryLimitedToFirst(200)`. On each batch: decrypt, write to the local DB in one transaction, then delete the delivered children in one multi-path write. The server holds a message only until every target device has it.
- Order: bundles carry per-sender-device sequence numbers; the receiver reorders and waits up to 3 s for a gap before asking the sender to resend.
- Idempotent: message ids dedupe repeats.
- **Test**: emulator test with 3 devices per person, 10,000 messages, random disconnects: every device ends with identical message sets, in order, and every mailbox is empty.

### 9.5 Receipts, presence, typing (cheap by design)
- Receipt cursors: a device writes "delivered up to seq N" and "read up to seq N" per sender device, coalesced to at most one write every 2 s. Senders listen to `/p/{pid}/c`. One cursor covers thousands of messages.
- Presence: written only on state change (debounced 1 s); `onDisconnect` sets `{s: 0, t: ServerValue.timestamp()}`. States in 11.13.
- Typing: heartbeat written at most every 3 s while typing; `onDisconnect` removes it; readers treat it as typing for 6 s after the last heartbeat.

### 9.6 Direct mode (peer to peer)
- When two devices are both online, they open a WebRTC data channel (signalled through `/p/{pid}/s`, STUN `stun:stun.cloudflare.com:3478` and `stun:stun.l.google.com:19302`). Messages and media between those two devices then go directly and never touch Firebase. Firebase is used only for devices not reachable directly.
- The data channel's DTLS fingerprint is carried inside the encrypted signalling, so nobody can sit in the middle.
- Direct mode is attempted automatically; if it fails (strict networks), the relay is used with no visible difference.

### 9.7 Peer sync for a device that was away
- A device returning after more than 24 hours asks any online device of either person for the messages after its last sequence numbers, over direct mode. If none is online, it shows "Catching up…" and retries every 60 s while the Room is open.

### 9.8 Free-plan budget and the honest ceiling
Per delivered text message over the relay: about 200 bytes (ciphertext ~90 B, base64, batching overhead, TLS). Each message goes to every other active device.

| Scenario | Downloads per message | Text messages per day that fit in 10 GB/month |
|---|---|---|
| Him 1 Mac, her Mac + phone (3 devices) | 2 | about 650,000 |
| 6 active devices | 5 | about 300,000 |
| 12 active devices | 11 | about 130,000 |

Receipts, presence and typing add about 15%. Media through the relay is the big cost: one compressed photo (~300 KB) to 2 devices costs as much as about 3,000 text messages.

**Plain answer**: with 3 to 6 active devices, 300,000 text messages a day fits on the free plan with direct mode covering times you are both online. With many devices and lots of media over the relay, the realistic ceiling is about 130,000 messages a day plus roughly 60 MB of relayed media a day. Storage (1 GB) is never a problem, because the server only holds undelivered items.

**Built-in meter and saver mode**: every device counts bytes it downloads from Firebase and shares the count (encrypted, in its cursor node). Room settings shows "This month: 4.1 GB of 10 GB". At 80% the app enters **saver mode**: receipts every 10 s, typing off over the relay, media over the relay limited to photos under 150 KB, videos only in direct mode. At 95%: text only over the relay; media waits for direct mode. At 98%: the relay carries only pairing, linking and the wipe command; everything else waits for direct mode or the 1st of the month. This hard stop exists because Firebase's documented behaviour on Spark is to turn the database off for the rest of the month once any limit is exceeded, which would also block the panic wipe. The meter adds every device's count (shared in the cursor nodes) plus a 10% safety margin, and the Health page (24) shows the Firebase console figure next to it so Claude Code can recalibrate. The meter resets on the 1st of each month (Firebase's billing cycle, Pacific time; the app uses that time zone for the reset).

### 9.9 Metadata kept small
- No names, no phone numbers, no emails in the database. Presence times are the only plaintext timing besides write times.
- Invites deleted on use; expired invites removed by any device that sees them.

---

## 10. Pairing and linked devices

### 10.1 Pairing the two of you (once)
1. In the Room's first-run screen (reached by the entry gesture with a new PIN), one person taps "Invite". The app creates `pid`, an invite, and shows a QR code plus a code of 4 groups of 4 digits, valid 10 minutes.
2. The other scans the QR with their Mac camera or phone, or types the code.
3. Both screens show the safety code (4 emojis + 12 digits). Both tap "They match".
4. **Consent screen, both must accept**: "Either of us can erase this chat, everywhere, at any time, and remove the app from every device. This cannot be undone." and "The same happens automatically if anyone enters a wrong PIN more than five times in a row on any device, or if either of us enters our wipe PIN." and "We'll both see each other's Rankwise devices, versions and activity in this app (section 12B)." Pairing finishes only after both accept.
5. Each person writes down their 12-word recovery phrase (shown once, then confirmed by picking 3 words).
- The pair is locked to exactly two people: rules allow device certificates only from the two person roots registered at pairing; a third person cannot join.

### 10.2 Linking more of your own devices (up to 6 each)
1. On a device you already use: Room settings > Devices > Link a device. Shows QR + code, valid 10 minutes.
2. On the new device: install Rankwise, use the entry gesture, choose "This is my device", scan or type.
3. The existing device signs the new device's certificate with the person root and sends it history (all messages and media) over direct mode, with a progress bar. Large histories copy at network speed (on the same Wi-Fi, about 1 GB per minute).
4. The partner sees a system notice "New device linked: Mac" and the safety code stays the same.
- Each device has a name you choose (only visible inside the Room) and shows last active time.

### 10.3 Unlinking a device
- Room settings > Devices > a device > Unlink. That device's certificate is removed, other devices stop sending to it, and a signed unlink notice tells that device to erase its Room the next time it connects. Its keys are useless for new messages from the moment of unlinking.

---

## 11. The Room: messaging features in detail

Every feature: **Behaviour**, **Edge cases**, **Test**. All standard messaging features are included; nothing here is optional. The Room is a single conversation filling the window: header, message list, composer. Android has the same features with Android gestures (swipe to reply, long-press for the reaction bar and menu).

### 11.1 Message list foundation

- **Behaviour**: AppKit `NSCollectionView` (Mac) and `LazyColumn` (Android) with variable row heights, bottom-anchored (newest at the bottom, opens scrolled to the first unread or the bottom), cell reuse, height caching keyed by `(messageId, width, textSize)`.
- Loads 200 messages around the anchor, pages 200 more when within 1,500 pt of either end, with scroll position preserved exactly (no jump) when older messages are prepended.
- Elastic overscroll at both ends (native).
- **Test**: seed 10,000,000 messages with mixed media; open in under 300 ms to first frame; scroll top to bottom with zero hitches in Instruments.

### 11.2 Bubbles and grouping

- **Grouping**: consecutive messages from the same person within 3 minutes form a group. Spacing 2 pt inside a group, 10 pt between groups.
- **Shape**: radius `lg` (18). Inside a group the corners on the sender's side are 6 pt where bubbles meet (top-of-group keeps 18 on top, bottom-of-group keeps 18 on bottom). Only the last bubble in a group has a tail (a small continuous curve, not a triangle), drawn as part of the same path so antialiasing is seamless.
- **Width**: max 66% of the list width, max 560 pt; min width fits the time + ticks row.
- **Time and ticks** sit inside the bubble bottom-right. If the last text line has room, they float on that line (WhatsApp-style); otherwise they get their own line. The decision is part of the cached layout so it never flickers.
- **Jumbomoji**: messages of 1 to 3 emoji and nothing else render at 48/40/32 pt with no bubble background.
- **Test**: snapshot tests for single, top/middle/bottom of group, with and without reply quote, jumbomoji 1/2/3, very long word (wraps by character), RTL text.

### 11.3 Date separators and the floating date

- A centred pill ("Today", "Yesterday", weekday name within the last 7 days, else "12 Nov 2026") between days, in the user's local time zone.
- While scrolling, a floating pill pinned near the top shows the date of the topmost visible message; it fades in after 100 ms of scrolling and fades out 1 s after scrolling stops.
- **Edge cases**: midnight rollover while the Room is open updates "Today"/"Yesterday" labels; time zone change.

### 11.4 Message status ticks

| State | Icon | Meaning |
|---|---|---|
| Pending | small clock (animated hands, 1 s loop) | Saved locally, not yet acknowledged by the server |
| Sent | one grey tick | Server acknowledged (`ack`) |
| Delivered | two grey ticks | At least one of the partner's devices confirmed storage |
| Read | two blue ticks | The partner actually saw it (11.5) |
| Failed | red exclamation circle | Gave up after retries (11.9); click to retry or delete |

- Transitions animate: the second tick slides in from 3 pt left with `fade`, grey to blue cross-fades over 0.25 s. Ticks only on outgoing messages.
- If the partner turned off read receipts (11.21), messages stop at Delivered, and you also stop sending read receipts (reciprocal, like WhatsApp).
- **Message info** (context menu > Info): sent, delivered, read times per partner device.
- **Test**: a two-device integration test drives every transition, including offline partner (stays at Sent), partner online but window not focused (Delivered only).

### 11.5 What counts as "read"

A message is read only when all are true: the Room is open and unlocked (not in Practice), the window is key and not occluded (`NSWindow.occlusionState.contains(.visible)`), and at least 50% of the bubble has been inside the visible list area for 500 ms. Read receipts are batched (one receipt "read up to eventId X" every 1 s at most).

### 11.6 Unread divider and opening position

- On opening the Room with unread messages, a full-width divider "3 unread messages" sits above the first unread, and the list opens with that divider near the top third of the view.
- The divider stays while the Room is open and disappears on the next open if everything was read.
- **Test**: 30 unread → opens at divider; 0 unread → opens at bottom.

### 11.7 Jump-to-latest button

- Appears (`jumpButton` motion) when the user is more than one screen-height above the bottom. Circular, 36 pt, material background, chevron-down, bottom-right above the composer.
- Shows a badge with the count of new messages that arrived while scrolled up (rolling digits). Clicking scrolls to the bottom; if the distance is more than 3 screens, jump near the bottom instantly then animate the last screen (Telegram behaviour, avoids a long fly-through).
- A second, smaller button (@-style) is not needed for two people. Instead: if a reaction to one of your messages arrives while scrolled up, the button shows a small heart dot; clicking jumps to that message first.
- **Edge cases**: new messages while scrolled up never move the scroll position; new messages while at the bottom auto-scroll smoothly; your own sent message always scrolls you to the bottom.

### 11.8 Composer

- AppKit `NSTextView` wrapped for SwiftUI. Grows from 1 to 8 lines with `layout` motion, then scrolls internally.
- Return sends; ⇧Return or ⌥Return inserts a newline (setting allows ⌘Return to send instead).
- Placeholder: "Message". Send button morphs from the microphone (empty) to the send arrow (has text) with a 0.2 s scale/rotate cross-fade.
- **Drafts**: saved encrypted on every change (debounced 300 ms), restored on open, survive lock, panic and relaunch. A draft is never sent by accident on lock.
- Paste: plain text by default (strip styles); images from the clipboard open the media preview (11.15).
- Drag and drop files/images onto the window: a full-window drop zone overlay with a soft dashed outline.
- Spellcheck on, autocorrect follows the system setting, smart quotes off in code spans.
- Emoji: ⌃⌘Space opens the system picker; also a `:` autocomplete for common emoji names (`:hea` → ❤️ suggestions above the composer).
- Formatting (WhatsApp-style, rendered live in the bubble, not in the composer): `*bold*`, `_italic_`, `~strike~`, `` `code` ``, ```` ``` ```` block. Bare URLs, emails and phone numbers become links.
- Max message length 4,096 characters; at 3,900 show a quiet counter.
- **Test**: draft survives panic + relaunch; 8-line growth animates without the list jumping; paste of rich text arrives plain.

### 11.9 Sending, offline queue and retry

- Optimistic: the bubble appears instantly with the clock, using the `send` motion.
- Outbox persisted in the DB in order; sent through direct mode or the Firebase relay (section 9) when connected; retried with exponential backoff (1, 2, 4, 8, 16, 30 s, then every 30 s) for 24 hours, then marked Failed.
- Order is preserved: message N+1 is never shown as sent before message N.
- Header subtitle shows "Connecting…" when the connection is down for more than 2 s, "Waiting for network" when the Mac is offline (`NWPathMonitor`).
- On reconnect, the inbox catches up (server pushes the backlog) before showing presence.
- **Test**: send 20 messages offline, reconnect: all arrive in order, each tick advances correctly, no duplicates (idempotent by `eventId`).

### 11.10 Reply (quote)

- Start a reply: hover action "Reply", context menu, ⌘R on a selected message, ⌘↑ / ⌘↓ to walk messages for reply (Telegram), or **trackpad swipe right** on a bubble (two-finger horizontal scroll gesture): the bubble follows the fingers with 0.5 resistance, a reply arrow fades and scales in behind it, crossing 56 pt fires the `.alignment` haptic and the arrow fills; releasing past the threshold starts the reply; the bubble springs back with `swipeReturn`.
- The reply bar appears above the composer (`layout` motion): coloured edge, sender name, one-line preview (or thumbnail + "Photo", waveform + "Voice note 0:12"), close button; Esc cancels.
- In the timeline, the quote sits at the top of the new bubble. Clicking it scrolls to the original with `scrollToTarget` and highlights it with a soft background pulse (0.9 s). If the original is not loaded, page to it; if deleted, the quote says "Original message was deleted" and is not clickable.
- **Test**: reply to a message 5,000 rows up, click the quote, it scrolls and highlights in under 600 ms.

### 11.11 Reactions

- Hover action or Force Click / right-click opens a reaction bar above the bubble: ❤️ 😂 😮 😢 🙏 👍 plus "+" for the full picker. `menuOpen` motion; each emoji scales up 1.3 on hover.
- **Double-click a bubble** = ❤️ (Instagram), with the heart burst.
- One reaction per person per message; choosing another replaces it; clicking your own chip removes it.
- Chips sit overlapping the bubble's bottom edge, `reactionPop` on add. Hover a chip to see who and when.
- Partner reacting to your message while you are in the Room shows the pop live; while in Practice, nothing visible (16.3).
- **Test**: rapid double-click toggling never leaves two reactions; reaction to a deleted message is discarded.

### 11.12 Typing and recording indicators

- Sent as a heartbeat (9.5) when the composer text changes, at most every 3 s while typing continues; cleared on send, on clearing the composer, on 5 s without keystrokes, on lock and on quick hide. The receiver shows typing for 6 s after the last heartbeat, so it never sticks.
- Shown in two places: the header subtitle "typing…" and a typing bubble at the bottom of the list (three dots, each 1.2 s breathe loop scale 0.6 → 1 and opacity 0.4 → 1, offsets 0.15 s). The bubble enters with `receive` and leaves with `fade`, and the list never jumps when it appears or goes (it sits in a reserved footer).
- If you are scrolled up, only the header shows it.
- "recording audio…" with a pulsing mic dot while the partner records a voice note; "choosing a GIF…" while their GIF panel is open; "sending a photo…" while a photo is being prepared.
- Ephemeral: never stored, never in notifications. Turning off "Show typing" stops sending and receiving it (reciprocal).

### 11.13 Presence: four exact states

What the header shows, per person, taking the "highest" state across all of that person's devices:

| State | Exactly when | Header subtitle | Avatar dot |
|---|---|---|---|
| 3. Typing | A typing heartbeat in the last 6 s | "typing…" + dots bubble | Green, pulsing |
| 2. In the chat | Room visible and unlocked, window is key (Mac) or chat screen resumed with screen on (Android), and input in the last 2 minutes | "in chat" | Green |
| 1. Online | App in the foreground on any device (Practice side, or Room open but idle more than 2 minutes, or Mac app active with Room locked) | "online" | Green ring (hollow) |
| 0. Offline | None of the above on any device | "last seen today at 9:41 pm" / "yesterday at 11:02 pm" / "12 Dec at 8:15 pm" | None |

- Each device writes its own state to `/p/{pid}/o/{uid}` only when it changes (debounced 1 s). `onDisconnect` writes `{s: 0, t: server time}`, so a crash or lost Wi-Fi shows offline within about 60 s (Firebase's disconnect detection).
- "Last seen" is the most recent time any of that person's devices left state 1 or higher.
- Disguise: being on the Practice side counts as "online", never as "in chat", so state 2 reveals nothing extra. Nothing presence-related appears outside the Room. No notification for "she came online" unless the person turns on "Tell me when she's online" (it then arrives as a disguised notification, section 14).
- Privacy: "Hide my last seen and online" (reciprocal: if you hide yours, you can't see theirs).
- Cost: about 50 tiny writes a day per device. Negligible.

### Read receipts (summary of 11.4 and 11.5)
- Clock: saved locally, not yet on the server. One grey tick: on the server (or delivered over direct mode to at least the relay). Two grey ticks: delivered to at least one of the partner's devices. Two blue ticks: read on any partner device (visible at least 50% for 500 ms while the Room is in state 2).
- Turning off read receipts is reciprocal (WhatsApp rule).

### 11.14 Edit and delete

- **Edit**: own text messages within 15 minutes (↑ in an empty composer edits your last message, Telegram). The composer shows an "Editing" bar with the original; Esc cancels. Edited messages show "edited" before the time; the partner's copy updates in place with a soft cross-fade. Edit history is not kept.
- **Delete for me**: removes locally with a 5-second Undo bar. Works on any message.
- **Delete for everyone**: own messages within 2 days. Replaced by an italic "This message was deleted" placeholder in both places, media chunks deleted from the relay and every device's store, quotes of it updated.
- **Test**: edit at 14:59 succeeds, at 15:01 the action is hidden; delete for everyone while the partner is offline applies when they reconnect, before they can view it (the delete is delivered in the same catch-up batch and applied before rendering).

### 11.15 Photos and files

- Attach via the paperclip, paste, or drag and drop. Preview sheet before sending: thumbnails strip for up to 10 items, caption field, "HD" toggle (default: long edge 2,048 px, JPEG/HEIC quality 0.8; HD keeps original up to 25 MB), "View once" toggle, remove item.
- Bubble shows the thumbnail instantly (inline in the message) with the exact aspect ratio reserved, a blurhash placeholder under it, and a circular progress ring while the full image uploads/downloads. Grids for 2 to 4 images sent together (album), "+N" overlay beyond 4.
- Click opens the viewer (`sheet` motion, zoom from the bubble's frame): pinch zoom, double-click zoom to 2x, ←/→ through all media in the Room, Esc or swipe down to close. Saving to disk is an explicit "Export…" with a warning that the file leaves the protected storage.
- EXIF/GPS stripped before encryption.
- Files (PDF etc.): file bubble with icon, name, size; Quick Look preview inside the app from a decrypted temp file in a private temp folder deleted on close.
- **View once**: blurred bubble "Photo · view once"; opening shows it once in the viewer with a small countdown-free badge; closing deletes it for the receiver and marks "Opened" for the sender. Cannot be exported or copied. (Screenshots can still happen; say so in the toggle's help text.)
- **Test**: a 12 MB photo shows a thumbnail in under 100 ms and completes upload with progress; the list never jumps when the full image arrives.

### 11.16 Voice notes

- Click the mic to start recording (or hold ⌘⇧V). While recording: live waveform, timer, slide-to-cancel equivalent (Esc or a cancel button), pause/resume, and "lock" is implicit on Mac (recording continues until you stop). Press stop to review: play the draft, scrub, delete or send. Max 15 minutes.
- Bubble: play button, waveform (60 bars from the stored amplitude array), duration, speed toggle 1× / 1.5× / 2×, scrubbing by clicking/dragging on the waveform (`.alignment` haptic at the start).
- Playing a voice note then auto-plays the next consecutive voice note from the same sender (WhatsApp).
- "Played" state: the partner's mic icon turns blue in your bubble once they played it.
- Playback pauses on panic, on lock, and when headphones are unplugged (never jumps to speakers mid-note). Option "Play through headphones only".
- On-device transcript (Speech framework, `requiresOnDeviceRecognition = true`): a "Transcribe" link under the bubble.
- **Test**: unplugging headphones mid-playback pauses; consecutive notes chain.

### 11.17 Link previews

- Generated by the **sender's** device (the receiver never fetches the link, so their IP is not exposed): title, site name, description, and a small image, fetched with `LPMetadataProvider`, encrypted inside the message. Shown above the text after the preview loads (with reserved height once known; while loading in the composer, a small skeleton above the composer the user can dismiss).
- Setting to turn link previews off.

### 11.18 Search in the Room

- ⌘F (only while the Room is open) opens a search field in the header. FTS5 search across message text and captions; results list with snippets and match highlighting; ↑/↓ or Return/⇧Return walks matches in the timeline, each jump scrolls and highlights the term.
- Filters: Photos, Voice, Links (a "Shared media" grid view in Room settings too).

### 11.19 Pinned and starred messages

- Pin up to 3 messages: a slim bar under the header shows the latest pin; click cycles and scrolls to each. Pinning is shared with the partner.
- Star (private bookmark) any message; "Starred" list in Room settings.

### 11.20 Sounds

Off by default in the Room (sound is a giveaway). When on: very short (under 120 ms), quiet custom sounds for send and receive while the Room is open, none while in Practice. Respect the system alert volume.

### 11.21 Privacy settings inside the Room

Read receipts (on/off, reciprocal), typing indicator (on/off), last seen and online (on/off, reciprocal), link previews (on/off), disappearing messages default (off / 24 hours / 7 days / 90 days, applies to new messages, shown as a system notice in the timeline for both), notification style (16.3), lock timeout, panic behaviour for calls.

### 11.22 Disappearing messages

Timer starts when the message is read (for the reader) and when it is sent (for the sender). Expired messages are deleted from the DB and media caches by a background sweeper every minute and at every unlock. Small timer icon next to the time on such messages.

### 11.23 Context menu (right-click, Force Click, long-press)

Reply, React, Copy, Edit (own, within 15 min), Pin, Star, Info (own), Select (multi-select for delete/copy), Delete. Copy uses the protected clipboard flow (16.2).

### 11.24 Keyboard shortcuts in the Room

| Shortcut | Action |
|---|---|
| Return / ⇧Return | Send / newline |
| ↑ (empty composer) | Edit last sent message |
| ⌘↑ / ⌘↓ | Select previous / next message for reply |
| ⌘R | Reply to selected message |
| ⌘E | Edit selected own message |
| ⌫ (message selected) | Delete selected |
| ⌘F | Search |
| ⌘J | Jump to latest |
| ⌘⇧V | Record voice note |
| ⌘⇧C / ⌘⇧X | Start voice call / video call |
| Esc | Cancel reply, edit, search or close viewer |
| Esc Esc, ⌘⇧H | Panic return |
| ⌘L | Lock (back to Practice, PIN required next time) |

The Room's shortcuts are not shown in the Practice Help menu.

### 11.25 System notices in the timeline

Small centred grey text for: pairing completed, safety code changed, device added/removed, disappearing timer changed, call summaries ("Video call · 12 min", "Missed voice call" with call-back button).

---

### 11.26 Forward within the chat
- Right-click > Forward (or select several with ⌘-click then Forward): re-sends the message(s) into the Room as new messages with a small "Forwarded" label. Media is not re-uploaded; the new message references the same encrypted blob. There is no forwarding outside the Room.
- **Test**: forwarding a 10 MB video creates no new relay upload (byte meter unchanged except the text bundle).

### 11.27 Scheduled messages
- Composer: right-click Send (Mac) or long-press Send (Android) > "Send later…" with quick picks (in 1 h, tonight 10:00 pm, tomorrow 8:00 am) and a date-time picker. Scheduled messages show in a "Scheduled (2)" bar above the composer; edit, send now or delete.
- The **sender's** device sends at the time. If that device is asleep or off at the time, any other of the sender's online devices sends it (the schedule is synced among the sender's devices); the earliest online device wins by a compare-and-set on a per-message claim in its own cursor node.
- **Test**: schedule on Mac A, close Mac A, Android B sends it within 60 s of the time.

### 11.28 Emoji and big emoji
- In-app emoji picker (search by name, recents, skin tone remembered). A message of 1 to 3 emoji only shows without a bubble at 40/32/28 pt (WhatsApp). Apple shows Apple emoji, Android shows Google emoji; that is expected.
- Emoji recents are stored inside the encrypted Room DB, not in the system's Character Viewer.

### 11.29 GIFs
- GIF button in the composer opens a panel: trending and search, powered by the GIPHY API called directly with `URLSession` (ephemeral) / OkHttp with no cache, **no GIPHY SDK** (no analytics, no tracking pixels; do not call GIPHY's analytics/pingback URLs). Rating filter pg-13.
- On send, the sender's device downloads the MP4 rendition (`fixed_width`, typically 100 to 400 KB), encrypts it and sends it as media. The receiver never contacts GIPHY. It plays as a silent loop, shown like a GIF, paused when off screen.
- GIPHY sees the sender's searches and IP address only while the GIF panel is open; it never sees who receives them.
- Needs a free GIPHY API key (section 21). It stays a beta key (100 calls an hour); for two people that is enough because: trending is fetched once an hour and cached on the device; search waits for 3 characters and 400 ms of no typing; results are cached for 24 hours per query; and the panel shows "GIFs are resting, try in a few minutes" if the hourly limit is hit. Production keys are for public apps and need GIPHY's approval, which a private app won't get, so the spec does not apply for one.
- GIPHY's terms require attribution: the panel shows the official "Powered by GIPHY" mark at its bottom edge (it reads as normal for a study app with GIFs).

### 11.30 Videos
- Attach videos up to 3 minutes. Compressed on the sender's device to 720p HEVC at about 2 Mbps with AAC audio (Mac `AVAssetExportSession` preset HEVC 1280×720; Android Media3 Transformer). Thumbnail and duration sent first so the bubble appears instantly.
- Sent over direct mode when the recipient device is online. When it is offline, videos under 15 MB go through the relay within the daily media budget (9.8); larger ones wait with a clock and "Sends when she's online".
- Player: inline tap to play (muted autoplay off), full-screen viewer, scrubbing, plays from an in-memory decrypting resource loader (`AVAssetResourceLoaderDelegate` on Mac, a custom Media3 `DataSource` on Android); never writes a decrypted file.

### 11.31 Media in general (photos, videos, voice notes, GIFs, files)
- Photos: 1,600 px long edge, JPEG quality 0.82 (about 300 KB); "HD" keeps 3,000 px. Voice notes: AAC 32 kbps mono (1 minute ≈ 240 KB) with a 64-point waveform sent in the message.
- Every media item: encrypted before it leaves the device, sent direct when possible, otherwise chunked into `/p/{pid}/f/{blobId}` and deleted by the last recipient device after download; any chunk older than 7 days is deleted by any device that sees it.
- All media is stored only inside the encrypted Room store on each device (section 13).

---

## 12A. Beyond chat (final decisions)

### 12A.1 Shared notes
- One shared notes page inside the Room (Room header > Notes): plain text with checklists, both can edit. Changes sync as small encrypted edits; conflicts resolved last-writer-wins per paragraph. History of the last 50 versions.

### 12A.2 Countdowns
- Countdowns pinned in the Room header ("Our next call: 2 days", "Her birthday: 41 days"). Create from Notes or right-click a date in a message. Day-of shows a small confetti in the Room only.

### 12A.3 Listen together
- Either person pastes a Spotify or YouTube Music link; the app shows "Listen together" with play/pause and position synced over direct mode (each device plays on its own account in its own app via the shared link; the Room only syncs start time and pause). No music is streamed by Rankwise.
- Works only when both are online in direct mode.

### 12A.4 Battery and mobile data on her Android phone
- One Firebase connection only while the app is in the foreground or the background service is running (14.4). No polling.
- Media auto-download on mobile data: photos and voice notes yes, videos and files only on Wi-Fi (setting).
- Direct mode on mobile data is used only for text and small media; large media waits for Wi-Fi unless she taps download.
- Images decoded to display size only; video thumbnails generated once.
- **Test**: 1 hour in the background with 500 incoming messages uses under 2% battery on a mid-range phone (Android battery historian) and under 10 MB of mobile data.

---
## 12B. Shared device and status panel (mutual, agreed at pairing)

**What it is:** both of you see exactly the same app details about each other's devices, and nothing outside the app. Shown on the pairing consent screen: "We'll both see each other's Rankwise devices, versions and activity in this app. Nothing outside the app."

Room header > tap the partner's name > **Devices & status**. Same screen for "You" and for the partner, side by side.

Per device (for both people):
- Device name, type (Mac or Android), model family (e.g. "MacBook Neo", "Android phone"), OS version.
- Rankwise version and whether it is the latest ("Up to date", "Update available: 1.4.3", "Update downloaded, restart pending", "Update failed: will retry").
- Presence state for that device (11.13) and last active time; which device each person is using right now (highlighted).
- Linked date; whether "Ping on this device" is on; notification permission on or off; background running allowed (Android).
- Connection: direct or relay right now; last successful sync time; messages waiting in its queue (count only).
- Storage used by the Room on that device (MB) and whether its history is complete or still catching up.

Shared history (last 100 events, both people): device linked, device unlinked, app updated (from → to), update failed, PIN reset, recovery phrase restore, safety code changed (key change), saver mode on or off, Firebase usage this month.

Rules:
- Strictly app data: no location, no other apps, no contacts, no battery level, no Wi-Fi names, nothing either person can't see about themselves.
- Each device publishes its status as one encrypted record (sealed to all member devices) in its cursor node, updated only when something changes and at most once a minute. Cost: a few KB a day.
- Symmetric by design: the code path that shows the partner's panel is the same one that shows your own; there is no setting that shows one side more than the other.

---

## 12. The Room: header and window

12.1 **Header**: avatar (initials on a gradient chosen from the safety code, or a photo the partner set), nickname (each person sets their own nickname for the other, local only), subtitle (presence/typing/connecting), call buttons, search, info. The header uses the toolbar material and stays fixed.

12.2 **Partner info sheet**: nickname, safety code, shared media, starred, pinned, devices, disappearing default, mute (local), wipe options.

12.3 **Wallpaper**: subtle line pattern by default; options for plain colours and a blurred photo (stored encrypted).

12.4 **Window**: the Room lives inside the same window as Practice (a second window would appear in the Window menu and Mission Control). Window title stays the Practice name at all times.

---

---

## 13. Local storage

- **Mac**: everything in `~/Library/Application Support/in.rankwise.practice/`. Room data in a subfolder `cache/s/` (neutral name) containing `c.db` (SQLCipher, 256-bit key) and `m/` (media, each file encrypted with its own key, random file names, no extensions). Never under Desktop, Documents or iCloud Drive.
- **Android**: app-private storage only (`filesDir`), same layout; `android:allowBackup="false"`, `android:fullBackupContent="false"`, data extraction rules exclude everything.
- The database key is random, wrapped by the PIN-derived key mixed with a device-bound key (Secure Enclave P-256 key on Mac, Android Keystore AES key with StrongBox when present).
- Message search: FTS5 table inside `c.db` (unicode61 tokenizer, `remove_diacritics 2`, prefix index 2 and 3). Never a separate index file.
- Media size limit per device: none on Macs; on Android, media older than 90 days is kept as a thumbnail and re-fetched from any of her Macs over direct mode when tapped (setting: 30 / 90 days / keep everything).

---

## 14. Disguised notifications (final)

**Protects against:** someone seeing a notification banner, the lock screen or Notification Centre and learning that she messaged you. Every chat notification looks like an ordinary JEE study reminder from Rankwise. (Same idea as Hush's "something is growing in your garden", made for JEE.)

### 14.1 What a chat ping looks like
- App name and icon: Rankwise (it is the app). No sender name, no message text, no count, no badge, no avatar.
- Text comes from a pool of believable study notifications in `shared/notifications.json`, filled with real chapter names and real numbers from that device's Practice data, for example:
  - "Daily practice set ready: Rotational Motion · 8 questions"
  - "Your doubt in Chemical Kinetics has a solution"
  - "Revision due: Definite Integration (last seen 6 days ago)"
  - "Mock Test 3 result is ready"
  - "Formula of the day: Kirchhoff's laws"
  - "Keep your 12-day streak: 2 questions to go"
  - "New PYQ set: JEE Main 2026 · Thermodynamics"
- At least 40 templates across 8 families. The generator never repeats the same template twice in a row, never the same chapter twice within 6 hours, and each notification opens the exact Practice screen it mentions (that set, that solution, that formula really exists), so tapping it is safe in front of anyone.
- Rate: one chat ping per burst. After a ping, further messages in the next 10 minutes create no new notification; a message after 10 quiet minutes creates a new one. Never more than 6 chat pings an hour.

### 14.2 How only you can tell a chat ping from a real reminder
- **Your cue word**: in Room settings each person picks a cue term from a list of real JEE terms (for example "Kirchhoff", "Bernoulli", "Le Chatelier", "Rolle's theorem"). Every chat ping contains that term naturally ("Formula of the day: Kirchhoff's laws"). The real study reminders never use that term (the generator excludes it). Nobody else knows your word.
- Real study reminders still come at your chosen reminder time, so notifications from Rankwise look normal on days you don't chat.

### 14.3 Lock screen, Notification Centre, other devices
- Lock screen: shows the same study text, which is safe to be seen. The notification uses a fixed thread identifier "Study" so it groups with real reminders.
- Notification Centre history: chat pings are removed from Notification Centre (`removeDeliveredNotifications` on Mac, `cancel` on Android) when the message is read on any device, when the Room is opened, and in any case after 30 minutes. Real study reminders stay as normal.
- Her devices: a ping shows only on devices where "Ping on this device" is on (default on for her first Mac and her phone, off for other linked devices, changeable per device). When she reads on one device, the pings on her other devices are removed within a few seconds (driven by the read cursor).
- A device never pings while the Room is open and in state 2 on that device.
- Sound: the same soft chime Rankwise uses for study reminders (bundled `ding.caf` / `ding.ogg`). Android channel name: "Study reminders" (one channel for both, so channel settings reveal nothing).

### 14.4 How notifications arrive when the app is in the background
- **Mac**: the app keeps running in the background after its window is closed (no Dock icon change), holding the Firebase connection. If the app is quit, nothing arrives until it is opened again (no Apple push without a paid developer account). "Open at login" (default on after pairing) keeps it running.
- **Android**: a foreground service (type `remoteMessaging`) keeps one Firebase connection open. Its required ongoing notification shows a real, useful study widget at minimum importance: "Today: 4 of 10 questions · 12-day streak", which looks like a study app's daily goal. Ask her to exclude Rankwise from battery optimisation during setup (the system prompt says "Let Rankwise run in background?", which is normal for study timers).
- **Test**: Android in Doze (`adb shell dumpsys deviceidle force-idle`) still shows a ping within 60 s of a message. If a phone model kills the service, the app falls back to a WorkManager check every 15 minutes and Room settings shows "Pings may be delayed on this phone".

---

## 15. Voice and video calls

- WebRTC audio and video calls between the two people (any of their devices; a call rings on all devices where the Room is unlocked or on "Ping on this device" devices as a disguised notification "Live doubt session starting: Electrostatics").
- Signalling encrypted through `/p/{pid}/s`. Media is end-to-end encrypted by WebRTC (DTLS-SRTP), fingerprints checked inside the encrypted signalling.
- STUN only (free). Calls connect on most home Wi-Fi and mobile networks, including IPv6 (Jio and Airtel support IPv6, which helps).
- **What's left (needs one more service)**: on strict networks (some college or office Wi-Fi, some carrier setups) calls need a TURN relay. The decided relay is Cloudflare Realtime TURN with a free Cloudflare account and a tiny Cloudflare Worker that mints 1-hour credentials; Cloudflare lists a free allowance and charges about $0.05 per GB beyond it. Until it is set up, a failed call shows "Couldn't connect on this network. Try another Wi-Fi or mobile data." This is the only piece outside the Firebase free plan, and it is optional.
- Call UI: full-window video with self-view picture-in-picture (draggable, snaps to corners with `layout` spring), mute, camera, speaker, end; quick hide ends the call instantly.
- Calls never appear in macOS Recents or Android call log (no CallKit or ConnectionService).

---

## 16. Leaks outside the window: every vector, fix and test

Each row: plain-English risk, the fix Claude Code must build, and how to verify it. A canary string (e.g. `ZQX-CANARY-7731`) is sent as a message in tests and must never be found anywhere outside the encrypted store.

| # | Leak | Protects against | Fix | Verify |
|---|---|---|---|---|
| 1 | Screenshots, screen recording, screen sharing | A screenshot or a shared screen shows the chat | Mac: `window.sharingType = .none` while the Room is shown (hides it from captures on macOS 26; may not on 15.x); when known screen-sharing or recording apps are running (Zoom, Meet in a browser tab cannot be detected, Teams, AnyDesk, TeamViewer, QuickTime, OBS) or the display is mirrored/AirPlayed, the Room blurs with "Paused while sharing" until dismissed. Android: `FLAG_SECURE` on the whole activity while the Room is shown (blocks screenshots, recording, casting and the recents thumbnail) | Mac 26: take a screenshot with ⌘⇧4 and record with QuickTime; Room area is blank. Android: screenshot shows black; recents shows a blank card |
| 2 | Spotlight | Someone searches and finds message text | Room folder contains `.metadata_never_index`; files are encrypted; no Core Spotlight for the Room; no `NSUserActivity` | `mdfind ZQX-CANARY-7731` returns nothing; `mdutil` shows no Room files indexed |
| 3 | Time Machine | An old backup holds the chat | Room folder marked `isExcludedFromBackup`; data encrypted anyway | `tmutil isexcluded <folder>` says excluded |
| 4 | iCloud Drive Desktop & Documents | Chat files synced to iCloud | Nothing written under Desktop or Documents; exports go only where the user saves them, with a warning | `find ~/Desktop ~/Documents -newer <start>` shows no app files |
| 5 | Clipboard and clipboard-history apps | Copied text pasted later or stored in a clipboard manager | Copy writes `org.nspasteboard.ConcealedType` and `TransientType` (honoured by Maccy, Paste, Raycast, Alfred); cleared after 60 s if still ours (changeCount check) and on lock or quick hide. Android: `ClipDescription.EXTRA_IS_SENSITIVE`, cleared after 60 s. Mac copies use `NSPasteboard.prepareForNewContents(with: .currentHostOnly)` so Universal Clipboard (Handoff) never sends them to other Apple devices | `pbpaste` after 61 s is empty; Maccy history has no entry |
| 6 | Notifications | Banner or history shows her name or text | Section 14 | `sqlite3` on the usernoted database contains no canary |
| 7 | Logs and crash reports | System logs record message text | No `print`; `os_log` with `.private`; Firebase logger level minimum; WebRTC logging off; Android `Log` stripped by R8 in release; crash reasons never include content | `log show --last 1h \| grep CANARY` empty; `grep -r CANARY ~/Library/Logs` empty; `adb logcat \| grep CANARY` empty |
| 8 | Temp files and caches | Decrypted photos or videos left on disk | Images decoded from `Data` in memory; video via resource loader; Quick Look from in-memory only; URLSession ephemeral; Coil memory cache only | `fs_usage` during viewing shows no writes outside the encrypted folder |
| 9 | Keychain | Someone opens Keychain Access and finds an odd entry | Our items: service "Rankwise", labels "Rankwise Sync" and "Rankwise Settings"; Firebase Auth's own item is consistent with Sync | Keychain Access search "Rankwise" shows only those names |
| 10 | Permission pop-ups | macOS or Android asks for access with a strange reason | Mic: "Rankwise records voice notes on questions." Camera: "Rankwise snaps photos of your handwritten doubts." Local network: "Rankwise syncs progress with your other devices nearby." Notifications: asked from the study reminder setup. All three features genuinely exist on the Practice side (6.2) | Read `Info.plist` and Android `strings.xml` |
| 11 | Screen Time and Digital Wellbeing | Parents see hours in an unknown app | Only "Rankwise" ever appears, as a study app; long hours read as heavy study | Screen Time shows Rankwise only |
| 12 | Login Items and background items | A strange item starts at login | `SMAppService.mainApp` registers Rankwise itself; System Settings shows "Rankwise" | Check System Settings > General > Login Items |
| 13 | Dock, app switcher, Mission Control, Recent Items | Window title or thumbnail shows the chat | One window, title always "Rankwise"; Room blurs instantly when the app deactivates (before Mission Control snapshots); no recent documents | ⌘Tab and Mission Control show Practice or a blur |
| 14 | Autocorrect and keyboard learning | The keyboard suggests words learned from the chat | Composer: automatic text completion, inline predictions, Writing Tools and spelling learning off; Android `IME_FLAG_NO_PERSONALIZED_LEARNING` | Type a rare word in the Room; it is never suggested in Notes |
| 15 | Storage size | Settings shows a study app using many GB | Offline question packs (6.9) explain the size | Settings > Storage shows Rankwise with packs |
| 16 | Memory and swap | Text recoverable from RAM or swap | Keys zeroed on lock; message views destroyed on lock; macOS swap and Android storage are encrypted by the OS | Memory graph after lock has no `Message` objects |
| 17 | Network inspection | Someone sees odd traffic | Only Firebase (explained by Sync), GIPHY while the GIF panel is open, STUN, and the update site | Little Snitch-style list matches |
| 18 | Firebase account and project | Someone sees a Google account or project with a revealing name | Project "Rankwise Sync" in a separate Google account named like a study account (21) | Read the console |
| 19 | Android recents and app info | Recent-apps card or app info reveals it | `FLAG_SECURE`; app label Rankwise; no extra launcher icons, no shortcuts, no widgets except the study goal | Look at recents and app info |
| 20 | Android notification channels | Channel names reveal a chat | One channel, "Study reminders" | Settings > Apps > Rankwise > Notifications |
| 21 | Photos app, Gallery, Google Photos backup | A received or captured photo turns up in the gallery or is backed up to Google Photos or iCloud Photos | Photos and videos live only inside the encrypted store. The in-app camera writes to app cache, encrypts, then deletes the file. No `MediaStore` inserts, no `PHPhotoLibrary` writes, no "save to gallery" button inside the Room. Received files are never written to Downloads | Gallery, Google Photos and Photos show nothing new after sending and receiving 5 photos |
| 22 | Android and Google backups, device transfer | A phone backup or a move to a new phone carries the chat | `android:allowBackup="false"`, `fullBackupContent="false"`, and `dataExtractionRules` excluding every domain for cloud backup and device transfer (Android 12+). Mac: app data in Application Support (never iCloud-synced), excluded from Time Machine (row 3) | `adb shell bmgr backupnow in.rankwise.practice` reports nothing to back up; a new-phone transfer brings only an empty Practice |
| 23 | Notification history | Android's notification history (Settings) or macOS Notification Center keeps old notification text | Only disguised Practice-style text is ever posted (14); nothing to keep | Turn on Android notification history; after 20 pings it shows only study reminders |
| 24 | Lock-screen and headphone media controls | Playing a voice note shows a "now playing" card on the lock screen, Control Centre, car or headphones | Voice notes play through `AVAudioPlayer` (Mac) and ExoPlayer with no `MediaSession` and no media notification (Android); nothing is published to Now Playing; playback pauses on lock or quick hide | Play a voice note and lock the screen: no media card anywhere |
| 25 | On-screen assistants (Circle to Search, Gemini, Apple Intelligence screen reading) and Android content capture | An assistant reads or summarises the visible chat | Android: `FLAG_SECURE` (blocks assist screenshots) plus `importantForContentCapture="noExcludeDescendants"` and `importantForAutofill="noExcludeDescendants"` on the Room root. Mac: no `NSUserActivity`, no App Intents or Shortcuts for the Room, Writing Tools off in the composer (row 14) | Long-press home for Circle to Search on the Room: it gets a blank screen |
| 26 | Keyboard clipboard and keyboard apps | Gboard or Samsung Keyboard keeps copied text or learns words | `EXTRA_IS_SENSITIVE` on clips (Gboard hides and does not keep sensitive clips); `IME_FLAG_NO_PERSONALIZED_LEARNING` and no suggestions in the composer. **Measure and report**: test the keyboard actually installed on her phone; if it ignores the flag, the Room shows a one-time tip to switch to Gboard for this app | Type a rare word in the Room, then in Google Keep: not suggested; Gboard clipboard shows nothing |
| 27 | Share sheet and direct-share targets | The Android share sheet suggests "share to her" or the Mac share menu lists the Room | No sharing shortcuts, no `ShortcutManager` dynamic shortcuts, no share extension; sharing into the Room only from inside the Room | Open the share sheet from Chrome: Rankwise appears at most as a plain app with no contact targets |
| 28 | Drag and drop out of the Room (Mac) | A photo dragged out becomes a normal file in Downloads or Desktop | Dragging media out of the Room is disabled; "Save to…" exists only in the photo viewer with a one-line warning that the saved copy is a normal file | Drag a photo to the Desktop: nothing happens |

---

## 17. "What if we get caught": one-person panic wipe (final)

### 17.1 Rules
- **Either person** can wipe. One person's action erases the whole Room for both people: every message, every photo, video, voice note, all keys and recovery data, on every linked device of both (up to 12), plus everything on Firebase, and removes the app wherever the OS allows.
- Both agreed to this at pairing (10.1 step 4). No second confirmation from the other person is ever needed.
- **Hold to wipe**: Room settings > Erase everything. A red button that must be held for 3 seconds while a ring fills (haptic ticks each second on Android, `.levelChange` at the end on Mac). Releasing early cancels.
- **Silent triggers**: the wipe PIN (7.2) and the wrong-PIN limit (7.2a) run the same wipe without any visible sign on the device where they happen.

### 17.2 What happens, in order (on the device that presses)
1. Write the signed wipe command to `/w/{pid}` and into every mailbox, and send it over every open direct connection.
2. Delete `/p/{pid}` (all mailboxes, cursors, presence, media chunks, device certificates).
3. Locally: delete the key-wrapping keys first (Keychain / Keystore items and the Secure Enclave key), so the encrypted store is unreadable even if file deletion is slow (crypto-shredding). Then delete `c.db`, the media folder, drafts and every Room preference.
4. Set the permanent closed state (17.4).
5. Mac: remove the app (17.3). Android: show the uninstall prompt (17.3). **Exception**: when the wipe was triggered silently (wipe PIN or wrong-PIN limit), the device where it happened skips this step and simply stays in Practice, looking exactly as it did a second earlier with all its real study history, because an app vanishing in front of someone would give the game away. All other devices follow step 5 when they receive the command.
- Steps 1 to 4 finish in under 2 seconds. The screen shows the Practice home immediately after the hold completes.

### 17.3 Removing the app itself (honest per platform)
- **Mac**: after the data is gone, the app unregisters its login item, deletes its Keychain items, deletes `~/Library/Application Support/in.rankwise.practice`, its caches, preferences (`defaults delete`), saved state, then moves its own bundle to the Trash and empties that item (`FileManager.removeItem` on `Bundle.main.bundleURL`), then quits. This works when the app is in `/Applications` and the user is an admin (the normal case). If deletion of the bundle fails (non-admin account, app on a read-only disk), the app stays as a pure study app (17.4). Traces the OS keeps: Screen Time totals for "Rankwise", and Launch Services' memory of the app; both just say a study app was used.
- **Android**: an app cannot uninstall itself without the person tapping "Uninstall" (only device-owner apps can, which isn't practical). So the app erases everything instantly, becomes a pure study app (17.4), and opens the system uninstall dialog (`ACTION_DELETE`) the next time it is in the foreground. If nobody taps Uninstall, it remains a normal JEE app with nothing else in it.

### 17.4 After a wipe: permanently a study app only
- A wiped install stores a closed flag inside Practice settings under a neutral key (`syncMigrationDone = 2`). From then on the entry gesture is not checked at all: typing any PIN in an answer field is just a wrong answer. No error, no hint, no timing difference.
- The Room code paths are unreachable on that install: the app never initialises the Room module, never connects to `/p`, and the Android build splits the Room into a dynamic module that is deleted (`SplitInstallManager.deferredUninstall`) on wipe; on Mac the bundle is removed anyway.
- **Re-pairing** is possible only as a brand-new install (Mac: delete and reinstall from the DMG; Android: uninstall and reinstall the APK) and a brand-new pairing with new keys, new recovery phrases and a new `pid`. Nothing from before can be restored.

### 17.5 Devices that are offline when the wipe happens
- Firebase data is already deleted, so they can't receive anything new.
- Every device checks `/w/{pid}` on launch and on every Room unlock attempt **before** showing anything. If the tombstone exists, it wipes silently and behaves as 17.4. The tombstone is tiny and stays forever.
- Until such a device connects, its encrypted store stays on its disk, locked by its PIN.
- **Test**: wipe from her phone while his Mac is offline; reconnect his Mac; the Room is gone before any Room UI renders, and the PIN no longer works.

### 17.6 Caught scenarios
| Situation | What you do | Result |
|---|---|---|
| Someone walks in | Esc Esc (or volume-down twice) | JEE question on screen in under 100 ms |
| Someone grabs the laptop while unlocked | Nothing needed if you walk away: auto-lock in 2 min, lid close locks instantly | Practice only |
| Someone demands you open the app | Use the decoy PIN | Answer marked correct, Practice only |
| You're forced to "unlock it" | Use your wipe PIN | Looks like a correct answer and stays in Practice; the whole Room is wiped everywhere |
| Someone tries to guess the PIN | Nothing | The sixth wrong try in a row wipes everything everywhere; the study app looks unchanged |
| Someone takes a device away | From another of your devices: Remove and erase (27.9), or hold Erase everything to end it for both | That device erases its Room the moment it connects |

---

## 17A. History backup and restore (final)

**Protects against:** a laptop or phone dying and taking the chat history with it. The history is only ever erased by the panic wipe.

### 17A.1 Where history lives
- **Every linked device of both people holds the full history** (text on all; full media on Macs, recent media on Android, 13). That is the backup: with you on 1 to 6 devices and her on 1 to 6, the history exists on up to 12 devices at once.
- Firebase is not used for long-term history: at 300,000 messages a day, the free plan's 1 GB would fill in about four weeks, and it would cost download quota to restore. Firebase only carries messages in transit.

### 17A.2 Restoring after a device dies
- If you have another linked device: on the new device, use the entry gesture with a new PIN, choose "This is my device", link from the other device (10.2). Full history copies over direct mode.
- If it was your only device (your MacBook Neo): on the new device, choose "Restore with recovery phrase", type your 12 words. Your person root comes back, your partner's device shows "Restore request from your new Mac" and she approves with one tap (and the safety code must still match). Her device sends the full history over direct mode.
- **Honest limit**: if every device of both people is lost at the same time, the history is gone. Nothing else stores it.

### 17A.3 Forgotten PIN
- From any other of your linked devices, or from your partner's device: Room settings > Devices > the device > Reset PIN. The forgotten-PIN device then accepts a new PIN with the entry gesture plus ⌥⇧Return (Mac) or a 2-second long-press on Check (Android), asks for your 12-word recovery phrase, erases its local Room and re-syncs the full history from the other devices.
- A completed PIN reset also sets that device's wrong-PIN counter (7.2a) back to 0.
- Without the recovery phrase and without another device, a forgotten PIN means that device's Room can't be opened; your history still lives on her devices.

### 17A.4 Wipe covers backups
- Because history exists only on the linked devices, the panic wipe (17) erases every copy. The recovery phrases become useless because no device or server holds anything they can unlock.

---

## 18. Performance: no lag at 300,000 messages a day

### 18.1 Targets (both platforms)
- Sustained 300,000 messages a day (3.5 per second average), bursts of 20 per second for 60 seconds, local history of 10 million messages (about one month at that rate) with no slowdown, and 100 million rows tested for search and open time.
- 120 fps on ProMotion Macs and 120 Hz phones; 60 fps on the MacBook Neo display. 99th-percentile frame time within one frame; no hitch longer than 2 frames.
- Room opens to the first frame in under 300 ms at any history size. Send-to-bubble under 16 ms. Search first results under 300 ms over 10 million messages.
- Memory: steady state under 400 MB on Mac and 250 MB on Android after 3 hours; growth between hour 1 and hour 3 under 5%.

### 18.2 Why Hush got laggy, and the rules that prevent it
Likely causes in Hush: listening to the whole chat on the server and re-reading it, keeping every message in one in-memory array, and re-rendering the whole list on each change. This spec forbids all three:
1. **Server listeners are tiny**: each device listens only to its own mailbox, which is emptied as messages arrive (9.4). Never a listener on history.
2. **The local encrypted DB is the source of truth**; the UI reads windows of 200 rows by keyset pagination (`WHERE sortKey < ? ORDER BY sortKey DESC LIMIT 200`), never `OFFSET`.
3. **Virtualised list**: `NSCollectionView` (Mac) and `LazyColumn` with stable keys and content types (Android). Only visible rows plus one screen above and below exist.
4. **Batched writes**: incoming messages are written in one transaction per 100 ms.
5. **One UI update per frame at most**: changes are coalesced and applied as a single diff (`NSDiffableDataSource` / Compose snapshot) on the next display-link tick.
6. **Scrolled up = no layout of new rows**: only the jump button's count changes.
7. **Text measured off the main thread** and cached by (message id, width, text size); images decoded off main to display size (`CGImageSourceCreateThumbnailAtIndex`; Coil size resolution).
8. **Bounded caches**: image cache 150 MB (Mac) / 64 MB (Android), layout cache 50,000 entries, both LRU.
9. **No timers per message**; relative times refresh once a minute for visible rows only.
10. **Receipts and typing never re-render bubbles they don't touch**; tick changes update only the tick view.

### 18.3 Soak test Claude Code must run before calling it done
- `SoakTest` target (Mac) and an instrumented test (Android) run against the Firebase Emulator Suite, never the live project, with a simulated partner sending 3 hours of traffic at 35 messages per second (10× the daily average) in this mix: 70% text, 10% reactions, 5% edits and deletes, 5% replies, 5% photos, 3% voice notes, 2% videos and GIFs. Meanwhile the test types, scrolls up and down, jumps to latest and opens media every few seconds.
- Pass: all 18.1 targets, measured with `XCTOSSignpostMetric` scrolling and hitch metrics, `XCTMemoryMetric`, Instruments Animation Hitches and Allocations (Mac), and Macrobenchmark `FrameTimingMetric` plus memory sampling (Android). Results written to `reports/soak-<date>.md`.
- Also: a 10-million-row seeded DB opens in under 300 ms and searches in under 300 ms.

---

## 19. Distribution, installing and updates (final)

### 19.1 Where the files live
- **Website**: a static Astro site (section 26) deployed to Vercel Hobby as its own project named `rankwise`, served at its free `rankwise.vercel.app` address (or the nearest free variant if taken; no custom domain, no cost). The site holds only pages, images, `/updates/mac.xml` and `/updates/android.json`.
- **Binaries**: GitHub Releases in a public repository `rankwise-app/downloads`, owned by a free GitHub organisation named `rankwise-app` (organisation membership is private by default, so his personal username never appears in any download URL). Release assets can be up to 2 GB each and are kept forever, which avoids Vercel's 100 MB upload limit and 30-day deployment retention. File names: `Rankwise-1.4.2.dmg`, `Rankwise-1.4.2.apk`.
- The site's download buttons and the update feeds link straight to the release asset URLs.

### 19.2 Mac install (free path, stated plainly)
- No paid Apple Developer Program, so no notarization; macOS says it "could not verify" Rankwise. The first-install path, once per Mac: open the DMG, drag Rankwise onto the Applications shortcut, open it, choose **Done** on the warning (not Move to Trash), then System Settings > Privacy & Security > scroll to Security > **Open Anyway** > enter the Mac password > Open. The download page (26.6) shows each step with screenshots.
- Signing: the app, Sparkle.framework and every helper are signed with one free **Apple Development** identity from a Personal Team in Xcode, with the hardened runtime on. Same Team ID everywhere means dyld loads Sparkle on downloaded copies, and a stable signing identity means Keychain items keep working across updates without prompts.
- **Translocation**: if Rankwise is opened from the DMG or Downloads, macOS runs it from a random read-only path and Sparkle can't update it. On launch the app checks for this and shows one sheet: "Move Rankwise to Applications to finish installing" with a keycap that moves it and relaunches.
- **Measure and report on build day**: (a) install from the real download URL on a second macOS 26 account and confirm that, after one Open Anyway, a Sparkle update installs and relaunches with no new Gatekeeper prompt; (b) note the Apple Development certificate's expiry date in `REPORT.md`. If (a) fails, the release notes on the site say "after updating, you may need to choose Open Anyway once"; nothing else changes.

### 19.3 Android install
- Signed APK with one release key (`rankwise-release.jks`, kept out of git, backed up offline by Kira). Every update must use the same key, or Android refuses it.
- First install today: open the download page in Chrome > Download anyway > Open > allow "Install unknown apps" for Chrome > Install > if Play Protect says "unrecognised app", More details > Install anyway. Play Protect stays on.
- **Developer verification (decision)**: Kira creates a free **limited distribution account** in the Android Developer Console on setup day, registers `in.rankwise.practice` with the release key, and adds her phone (and any other Android device they use, up to 50). Then installs and self-updates keep working after verification reaches India in 2027, with no ID and no fee. Claude Code reads the console's current registration steps on setup day and writes them into `SETUP.md`. Fallback if registration is unavailable: install and update from his Mac with `adb install -r` (USB debugging on, then off again).

### 19.4 Self-updates (disguised and signed)
- **Mac**: Sparkle 2 with EdDSA signatures; appcast at `https://<site>/updates/mac.xml`, enclosure URLs pointing at the GitHub release asset; Sparkle's standard window "A new version of Rankwise is available"; checks daily. Sparkle refuses any file whose EdDSA signature fails.
- **Android**: the app fetches `/updates/android.json` daily `{version, url, sha256, sig}`; `sig` is an Ed25519 signature over version and sha256 with a release key whose public part is in the app. If valid and newer, it downloads into app-private storage, checks SHA-256 and signature, and installs via `PackageInstaller` (one "Update" tap). A tampered file is deleted.
- Release notes talk only about Practice ("New: 2025 PYQs, faster mock tests"). Room changes are never mentioned anywhere.
- `tools/release.sh` builds both apps, signs them, creates the GitHub release with `gh`, writes the appcast and JSON into the site, deploys the site with the Vercel CLI and prints a summary.

### 19.5 Built to need almost no upkeep
- No servers of your own, no paid services, no Cloud Functions, no scheduled jobs. Firebase Realtime Database's protocol and the Auth anonymous sign-in have been stable for years.
- Things that could break without upkeep, and what happens: a future macOS changing capture or Keychain behaviour (app still works; one protection may weaken); Android tightening background services or sideloading (pings delayed; install via adb); Firebase deprecating an SDK version (current version keeps working for years; Google announces long before); GIPHY changing its API (GIF panel shows "GIFs unavailable", everything else works); the Google account being deleted after 2 years of inactivity (sign in to it once a year).
- Every external dependency failure degrades one feature, never the chat.

---

## 20. Build order (milestones) and acceptance

Section 28 is the authoritative step-by-step order; this list is the short version.


1. Repo, XcodeGen and Gradle projects, design tokens, Practice shell with sidebar and Today on Mac. Test: checklist 5.5 items 1, 2, 8.
2. Practice content: syllabus, importer, verifier, 1,000 questions, formula sheets, practice and test screens, stats, reminders. Test: verifier passes; a full mock can be taken and scored.
3. Crypto core in Swift and Kotlin with shared vectors. Test: all vectors pass on both.
4. Firebase rules + emulator tests; delivery, receipts, presence, typing. Test: 9.3 and 9.4 tests.
5. Hidden entry, PINs (Room, decoy, wipe PIN), wrong-PIN limit, lock, quick hide. Test: 7.1 to 7.4 and 7.2a tests.
6. Room on Mac: list, bubbles, composer, send/receive, ticks, replies, reactions, edit, delete, search, emoji. Test: section 11 tests.
7. Pairing, safety code, consent, recovery phrase, linking up to 6 devices, unlinking, peer sync. Test: 3 devices per person stay identical.
8. Disguised notifications and background delivery. Test: section 14 tests.
9. Media: photos, voice notes, GIFs, videos, direct mode, relay chunks, meter and saver mode. Test: byte meter matches Firebase console within 10% over a day.
10. Panic wipe, wipe PIN, wrong-PIN limit, closed state, self-removal, restore and forgotten PIN. Test: 7.2a, 17.5 and 17A tests.
11. Android app reaching parity with milestones 1 to 10.
12. Calls, shared notes, countdowns, listen together, scheduled messages, status panel (12B), Health page (24).
13. Leak table tests (16), soak test (18), release script and download site (19).

---

## 21. Setup only you can do (Claude Code cannot do these for you)

1. **Google account**: make a separate Google account used only for this, named like a study account (for example "rankwise sync" style). Turn on 2-Step Verification.
2. **Firebase**: in that account, create project "Rankwise Sync" (Spark plan, no card). Enable Authentication > Anonymous. Create a Realtime Database in asia-southeast1 in locked mode. Add a macOS/iOS app and an Android app (`in.rankwise.practice`), download `GoogleService-Info.plist` and `google-services.json` into the repo. Claude Code deploys the rules with the Firebase CLI after you run `firebase login`.
3. **GIPHY**: create a free developer account and an API key; paste it into `Secrets.xcconfig` and `local.properties`.
4. **Signing**: in Xcode, add your Apple ID as a personal team. Create the Android release keystore when Claude Code asks, and keep a copy on a USB drive.
5. **Sparkle and Android update keys**: run the key-generation commands Claude Code prints; keep the private keys offline.
6. **GitHub**: create a free organisation `rankwise-app` (keep your membership private) and run `gh auth login` once so `tools/release.sh` can publish releases.
7. **Vercel**: run `vercel login` once; Claude Code creates the `rankwise` project and deploys the site.
8. **Android Developer Console**: create a free limited distribution account and register the app and her phone (19.3), following `SETUP.md`.
9. **Optional, for calls on strict networks**: a free Cloudflare account, a Realtime TURN key, and `wrangler deploy` of the credential Worker Claude Code writes.
10. On each device: install, allow notifications, allow background running on Android, pair, write down the recovery phrase.

Section 28 says at which point in the build each of these is needed, so Claude Code asks for each one only when it is about to use it.

---

## 22. Android client specifics

- Same features, motion tokens, notification pool and protocol as the Mac app; Compose UI follows the same tokens.
- Room in a separate dynamic feature module (`:feature-s`, neutral name) loaded only after a correct PIN; removed after a wipe (17.4).
- `FLAG_SECURE` on the Room activity; app content hidden from recents; `setRecentsScreenshotEnabled(false)` on Android 13+.
- Quick hide: volume-down twice, or leaving the app (`onStop` locks immediately).
- Launcher: one icon, label "Rankwise"; no app shortcuts; no Room widgets; the only widget is "Today's goal".
- App info screen: storage explained by offline packs; permissions match Practice features.
- Keyboard: `IME_FLAG_NO_PERSONALIZED_LEARNING` and no suggestions saving in the composer.
- Background: one foreground service of type `remoteMessaging` (manifest permission `FOREGROUND_SERVICE_REMOTE_MESSAGING`, constant `FOREGROUND_SERVICE_TYPE_REMOTE_MESSAGING`) showing the study-goal notification (14.4); WorkManager fallback. If Android refuses to start it (for example from boot on a strict phone), the Health page logs it and WorkManager takes over.
- Linking: her phone scans the QR from her Mac or types the code.

---

## 23. What fits in one day with Claude Code (be realistic)

Everything in this spec is several weeks of work for a team. In one long day, Claude Code can build a strong first version if you stay strict about order. Ranked:

**Build today (in this order, stop wherever the day ends)**
0. See also the full feature tier table in section 25. Section 28 turns this list into the exact build sequence.
1. Mac Practice side with Today, Chapters, Practice, formula sheets for all units, 300 original questions, one full mock test.
2. Crypto core, Firebase rules, delivery with delete-after-delivery, receipts, presence, typing.
3. Hidden entry, PINs, auto-lock, quick hide.
4. Mac Room with text, ticks, replies, reactions, edit, delete, emoji, search, offline queue, jump to latest, the motion system.
5. Pairing with safety code, consent and recovery phrase; linking a second device.
6. Disguised notifications.
7. Panic wipe with closed state and self-removal, the wipe PIN and the wrong-PIN limit (7.2a).
7b. Health page with export (24), so later problems can be fixed by Claude Code from a report.
8. Photos and voice notes over direct mode and relay.

**Likely spills to a second session (stage these)**
9. Android app (a full second app; the biggest single item).
10. Videos, GIFs, scheduled messages, shared notes, countdowns.
11. 700 more previous-year questions and the remaining mocks (content import is slow to verify).
12. Calls and listen together.
13. Full leak test pass and the 3-hour soak test (the soak test alone takes 3 hours to run).
14. Download site, Sparkle and Android self-update.

**Cut if time is short**: listen together, countdowns, scheduled messages, BITSAT extra sections, offline packs (use a smaller question bank instead).

Since you plan to stop after today, the honest recommendation is to ship items 1 to 8 as a Mac-only first version today, with updates enabled, and run one more Claude Code session for Android when you can. Without Android, she uses her Mac.

---

## 24. Health page and the "Claude, look at the app" fix loop

**What it's for:** you open one screen and see at a glance whether everything works on every device, yours and hers. When something is red, you export one file, give it to Claude Code, and it finds the cause, fixes it, tests it and ships an update.

### 24.1 Where it lives (disguise)
- Inside the Room only: Room settings > Health. Nothing about the Room shows outside.
- Practice also has an ordinary Settings > About > "App diagnostics" screen that shows only Practice items (content packs, sync, reminders, version). It looks like any study app's diagnostics page.

### 24.2 Human view
- Top: one overall light (green, amber, red) and a one-line verdict: "All good on 4 devices" or "Her phone: pings delayed since 9:12 pm".
- A grid with one row per subsystem and one column per device (both people), each cell a coloured dot. Tap a cell for: status, since when, the last error code with a plain-English explanation, count in the last 24 h, and "What to do" (for things you can fix yourself, like allowing background running).

| Subsystem | Green when | Amber when | Red when |
|---|---|---|---|
| Firebase connection | Connected | Reconnecting under 2 min | Down over 2 min while online |
| Delivery | Mailbox empties within 5 s | Lag 5 to 60 s | Lag over 60 s or messages stuck |
| Decryption | 0 failures | Any retryable failure | Any permanent failure |
| Order and gaps | No gaps | Gap waiting under 30 s | Gap unresolved |
| Direct mode | Connected or not needed | Falling back to relay | Never connects for 24 h |
| Media | All transfers complete | Retrying | Failed transfer |
| Notifications | Permission on, last ping on time | Delayed pings | Permission off or service killed |
| Presence and typing | Updating | Stale over 2 min | Not updating |
| Calls | Last call connected | Needed relay | Failed to connect |
| History completeness | Complete | Catching up | Missing ranges |
| Updates | Latest | Update available | Update failed |
| Firebase usage | Under 80% | 80 to 95% (saver mode) | Over 95% |
| Local database | Integrity OK, size | Size over 20 GB | Integrity check failed |
| Performance | No hitches | Hitches in last hour | Frame budget missed repeatedly, slow open |
| Crashes | None in 7 days | 1 in 7 days | 2 or more |

### 24.3 What each device records (and never records)
- Structured events with an error code, counts, timestamps, durations, device id (random), app version and build, OS version, model family, memory, DB size, Firebase bytes, frame-time histogram, last 20 crash reports.
- Crashes: Mac uses `MetricKit` (`MXCrashDiagnostic`, `MXHangDiagnostic`) plus the app's own uncaught-exception handler; Android uses `ApplicationExitInfo` and an uncaught-exception handler. Stack frames are stored with the build's UUID so they can be symbolicated with the dSYM / R8 mapping kept in the repo for each release.
- **Never recorded**: message text, media, file names, link URLs, search terms, keys, PINs, recovery phrases, names, Wi-Fi names, location, contacts. Enforced by a typed event API that only accepts codes and numbers (no free-text fields), plus a test that scans an exported report for the canary string.
- Stored in the encrypted Room DB, rolling 14 days, capped at 5 MB per device.

### 24.4 How her devices' health reaches your Mac
- Each device sends a compact health summary (encrypted like a message, to all member devices) when its state changes, at most every 5 minutes, about 1 KB. The full 14-day log is sent only when someone taps "Collect full report", over direct mode.
- So your Health page shows her devices too, and she sees yours (same rule as 12B).

### 24.5 Export for Claude Code
- Room settings > Health > "Export report" (Mac) writes two files to a folder you choose: `health-<date>.json` and `health-<date>.md`. "Copy summary" puts the Markdown on the clipboard (as concealed data, cleared after 60 s).
- `health.json` schema (versioned, `schema: "rankwise.health/1"`): `generatedAt`, `pair` (random id hash only), `devices[]` with `platform`, `model`, `os`, `appVersion`, `build`, `buildUUID`, `subsystems{}` (status, since, lastCode, counts), `events[]` (code, at, count, context numbers), `crashes[]` (signal or exception type, frames with image UUID and offset, appVersion), `performance` (open time p50/p95, hitch counts, memory), `firebase` (bytes this month, saver mode), `dependencies` (Firebase SDK, WebRTC, Sparkle versions).
- `health.md`: the same data as a readable summary, worst problems first, each with its error code and the "Where to look" pointer from the catalogue.

### 24.6 Error-code catalogue (`HEALTH.md` in the repo)
- Codes are stable strings: `NET-001` Firebase disconnected, `DLV-002` mailbox not emptying, `DEC-003` decryption failed (unknown key), `SEQ-004` gap unresolved, `P2P-005` direct mode failed, `MED-006` chunk missing, `NTF-007` notification permission off, `NTF-008` Android service killed, `PRS-009` presence stale, `CAL-010` ICE failed, `HIS-011` peer sync stalled, `UPD-012` update signature rejected, `UPD-013` install failed, `FBQ-014` quota above 80%, `DB-015` integrity failure, `PRF-016` frame budget missed, `PRF-017` slow open, `CRS-018` crash, `WIP-019` wipe tombstone seen but wipe incomplete.
- For each code, `HEALTH.md` lists: meaning, likely causes, the exact source files and functions responsible (Mac and Android), how to reproduce (an emulator test or a fault-injection flag), and the regression test that must be added.
- A CI check fails the build if code emits an error code missing from `HEALTH.md`.

### 24.7 Runbook for Claude Code (`CLAUDE.md` section "When given a health report")
1. Read `health.md`, then `health.json`. List the red and amber items, worst first.
2. Symbolicate crashes with the matching dSYM / mapping file from `releases/<version>/`.
3. Look up each code in `HEALTH.md`, open the listed files, reproduce with the listed emulator test or fault-injection flag.
4. Fix, add a regression test named after the code (for example `test_DLV002_mailboxDrainsAfterReconnect`), run the full test suite, the leak canary scan and a 20-minute short soak.
5. Bump the version (patch), write release notes about Practice only, run `tools/release.sh` to build and sign the DMG and APK, update `/updates/mac.xml` and `/updates/android.json`.
6. Print the files to upload to the website and a one-paragraph summary of what was fixed.
- Devices pick up the update within a day (19.4); the Health page shows each device's version turning green as they update.

### 24.8 Test
- Fault-injection flags (debug builds only) trigger every code; the Health page shows the right colour and text for each; the exported report validates against `shared/health.schema.json` and contains no canary text.

---

## 25. More features, with build tiers (final)

Tiers: **Today** = in the one-day build. **Next update** = the next Claude Code session, shipped as an update (19.4). **Later** = after that. Everything here stays inside the Room, inside the Firebase free plan (big data goes over direct mode), and never uses location.

### 25.1 Tier table

| Feature | Tier | Where specified |
|---|---|---|
| Auto-lock (1, 2 or 5 min; default 2) and lock on sleep, lid close, screen lock | Today | 7.3 (adds a 1-minute option) |
| Starred messages | Today | 11.19 |
| Voice notes with 1×, 1.5×, 2× speed and continuous play of consecutive notes | Today | 11.16, 25.2 |
| Drafts that sync across your devices | Today | 25.3 |
| Search filters (photos, videos, links, voice, starred) and jump to a date | Today | 25.4 |
| Voice and video calls | Next update | 15 |
| Disappearing messages and view-once photos and videos | Next update | 11.22, 11.15 |
| On-device voice-note transcript | Next update | 11.16 |
| Shared album | Next update | 25.5 |
| Chat themes | Next update | 25.6 |
| Custom sticker packs | Next update | 25.7 |
| Doodle pad (draw together) | Next update | 25.8 |
| Study together timer | Next update | 25.9 |
| Thinking-of-you tap | Next update | 25.10 |
| Undo send (5 seconds) | Next update | 25.11 |
| Quiet hours ("sleeping") status | Next update | 25.12 |
| On this day memories | Later | 25.13 |
| Open-when letters (time capsule) | Later | 25.14 |
| Watch together | Later | 25.15 |
| Our stats | Later | 25.16 |
| Message effects (confetti, hearts, slam) | Later | 25.17 |
| Quick replies | Later | 25.18 |
| Shared notes, countdowns, listen together, scheduled messages | Next update | 12A, 11.27 |

### 25.2 Voice note playback
- Speed button on the bubble cycles 1× → 1.5× → 2× (pitch preserved: `AVAudioUnitTimePitch` on Mac, `PlaybackParameters` on Android); the choice is remembered.
- When a voice note ends, the next unplayed voice note from the same person plays automatically with a soft tick between them.
- Played notes turn the mic icon blue for the sender ("listened"), using the read cursor.

### 25.3 Drafts that sync
- The composer text (and reply target) is saved locally every 500 ms of no typing and sent to your own other devices as a tiny encrypted record (over direct mode when possible, otherwise the relay, at most once every 5 s). Opening the Room on another device shows the same draft. Cleared on send and on quick hide (quick hide clears only the visible text; the draft stays encrypted).

### 25.4 Search filters and jump to date
- Search panel chips: All, Photos, Videos, Links, Voice, Files, Starred, and "From: me / her". A calendar button jumps to the first message of any day (with an on-the-fly date index).
- Media grid view for Photos and Videos results.

### 25.5 Shared album
- Room header > Album: every photo and video ever sent, grouped by month, plus an "Our favourites" album either person can add to (right-click > Add to favourites). Synced as tiny encrypted records; media itself is already on each device.
- Viewer with swipe, zoom, jump to the message.

### 25.6 Chat themes
- 6 bubble gradients and 6 doodle wallpapers within the chosen visual direction (5.1), plus a plain colour. Each person sets their own view; "Set for both of us" sends a small encrypted theme record and shows a system notice ("You changed the theme").

### 25.7 Custom sticker packs
- Make a sticker from any photo: the subject is cut out on the device (Vision `VNGenerateForegroundInstanceMaskRequest` on Mac; ML Kit Subject Segmentation on Android), with a white outline. Saved as WebP up to 512 px (about 40 KB) into "Our stickers", which syncs to both people over direct mode.
- Sticker panel next to emoji and GIFs; stickers send as media without a bubble, with `reactionPop` on arrival.

### 25.8 Doodle pad
- Composer + > Doodle: a canvas with 6 pens, eraser, undo. Send as a picture, or "Draw together": both canvases connect over direct mode and strokes appear live on both screens (strokes are tiny vector points, under 1 KB/s). Saved doodles go into the album.
- Only available in direct mode (both online).

### 25.9 Study together timer
- A shared focus timer (25/5 or custom). Both see each other's countdown and "focusing" status in the Room header; the Room mutes pings from each other while both are focusing. Each finished session also counts as real study time on the Practice side (Stats > Study time), which fits the disguise.

### 25.10 Thinking-of-you tap
- Long-press the partner's avatar: sends a single heart pulse. If her Room is open, a soft heart floats across her screen with a gentle haptic on Android; if not, it arrives later as a small heart in the chat. It never creates a notification of its own.

### 25.11 Undo send
- For 5 seconds after sending, the new bubble shows "Undo" in the ticks row. Messages are held locally for that time (text only; media sends immediately). Setting: on by default, can be turned off.

### 25.12 Quiet hours status
- Each person can set quiet hours (e.g. 11:30 pm to 7:00 am). During them the partner sees "sleeping" instead of last seen, and pings to that person's devices are held until quiet hours end (messages still arrive silently).

### 25.13 On this day memories
- Room header > Memories: messages, photos and voice notes from this date in earlier months and years, starred ones first. A small "1 year ago today" card appears at the top of the Room once on anniversaries of the first message. Built from the local history only.

### 25.13a Keepsakes (built 15 Dec, Kira)
- Study pulse: the flame in the notes header sends a wordless "thinking of you"; theirs glows with a count. Highlights: hold a note > Highlight; the box's Highlights page is a shared timeline of highlights and every voice note. Next revision: a countdown to the next meetup shown as a revision date. Presence lamp: a dot beside the title, ring when their app is open, filled when they are in the notes; no words. Ops: pu, hl, cd, lt, ltk, ltx, and own-only lko.

### 25.14 Open-when letters
- Write a message that stays sealed until a date or until the partner opens it ("Open when you're stressed before a mock"). Shows as a sealed envelope; the content is encrypted with a key released by the sender's devices at the unlock date (sent like a scheduled message), so even the receiver's device can't read it early.

### 25.15 Watch together
- Paste a YouTube link: both devices open the video in the Room's player (each streams it from YouTube itself) and play, pause and seek stay in sync over direct mode. Small chat strip beside the video.

### 25.16 Our stats
- Inside the Room only: days chatted in a row, total messages, most-used emoji, longest call, first message date. Computed locally; never sent anywhere.

### 25.17 Message effects
- Hold the send button (Mac: right-click Send) > Confetti, Hearts, Slam, Gentle. The effect plays once on the receiver's screen when the message is first seen. Respects Reduce Motion.

### 25.18 Quick replies
- Save up to 20 phrases; type "/" in the composer to pick one. Stored in the encrypted DB and synced to your own devices.

---

## 26. The download website (final)

### 26.1 What the research shows, and what we take
- **MARKS (getmarks.app)**: a single-product page. One headline ("The IIT JEE & NEET Prep App"), one line listing what's inside (PYQs, custom tests, quiz mode, formula cards), three big counters, store badges. Clear and confident. We take the single-product shape and the big counters.
- **Physics Wallah (pw.live)**: counters that roll digit by digit, testimonials with ranks, study-resource cards, a long "about" footer. We take rolling counters and resource cards; we leave the mega-menu and testimonials.
- **Unacademy's JEE page**: long, plain informational content (exam pattern, syllabus, dates, FAQ) under the marketing. We take a real syllabus page and an honest FAQ, because informational pages make a study product feel established.
- Allen's and Embibe's sites could not be read by the research tools on 13 Dec 2026 (bot block and page error), so nothing is taken from them.
- **Honesty rule**: no invented download counts, ratings, toppers or testimonials. Counters show real facts about the app: "1,000 questions", "54 chapters", "4 full mocks", "0 ads".

### 26.2 Pages and URLs
| URL | Content |
|---|---|
| `/` | Home: nav, hero, counters, four feature rows, screenshots, syllabus teaser, download block, FAQ, footer |
| `/download` | Detects Mac or Android and shows the matching keycap first; both always available; version and size under each |
| `/download/mac` and `/download/android` | The file starts downloading, and the page shows the illustrated install steps (26.6) |
| `/syllabus` | JEE Main 2026 syllabus by subject and unit, generated from `shared/content/syllabus.json`, maths with KaTeX |
| `/changelog` | Practice-only release notes generated by `tools/release.sh` |
| `/privacy` | Short and true: "Rankwise keeps your study progress on your devices and syncs it through an anonymous account. No ads, no analytics, no tracking, no cookies." |
| `/updates/mac.xml`, `/updates/android.json` | Update feeds (19.4) |
| `/404` | A paper plane that missed the bin: "This page isn't in the notebook." |

### 26.3 Layout of the home page (desktop 1200 px content width; mobile single column)
1. **Nav** (sticky, `paper` with grain, 64 px): app icon + "Rankwise" wordmark (Nunito 800); links Features, Syllabus, FAQ; an M keycap "Download".
2. **Hero**: left, headline in Nunito 800 at 56 px with a marigold highlighter swipe under "exam day": **"Practice like it's exam day."** Sub-line (Inter 20 px, `inkSoft`): "Every JEE Main chapter, 1,000 questions with full solutions, real mock tests and formula sheets. Free, works offline, no ads." Two L keycaps: "Download for Mac" (sky) and "Download for Android" (mint, ink label); below them in caption size: "Version 1.4.2 · macOS 15 or later · Android 10 or later". Right: a Mac window screenshot of Today, framed as a sticker with a die-cut white edge, rotated −2°, a phone screenshot overlapping it rotated +3°, a strip of washi tape across their corner, and one Kalam margin note with a hand-drawn arrow: "your weak chapters, found for you".
3. **Counters strip**: four counters that roll up when scrolled into view: 1,000 questions · 54 chapters · 4 full mocks · 0 ads.
4. **Four feature rows**, alternating sides, each with a riso illustration and a screenshot: "Chapter-wise previous-year questions", "Mocks that feel like the real CBT" (timer, palette, +4/−1 marking), "Formula sheets you'll actually use", "Your weak chapters, found for you". Each has two lines of copy, no more.
5. **Screenshot carousel**: 6 screens (Today, a question with LaTeX, mock in progress, results, formula sheet, stats) in device frames; drag or arrows; no autoplay.
6. **Syllabus teaser**: three subject cards with unit counts (20 Physics, 20 Chemistry, 14 Maths) linking to `/syllabus`.
7. **Download block**: both L keycaps again, plus "How to install" links to the step pages.
8. **FAQ** (accordion, 6 items): Is it free? Does it work offline? Why does my Mac say it can't verify the app? (honest: made by students, not notarised, which costs US$99 a year; steps linked). Why does Android warn me? Where do the questions come from? (NTA papers and answer keys, plus original practice questions). Does it track me? (no).
9. **Footer**: "Made by students, for students." Links: Privacy, Changelog. No names, no location, no social links, no email.

### 26.4 Visual design (Notebook Pop on the web)
- **Tokens**: generated from `shared/design/tokens.json` into `site/src/styles/tokens.css`, so every colour, radius and spring is identical to the apps. Day only on the web unless the visitor's system is dark, then Night notebook via `prefers-color-scheme`.
- **Paper**: `paper` background with the same grain PNG (`background-blend-mode: multiply`, 3.5%); hero section has faint ruled lines every 32 px and a margin line.
- **Type**: Nunito (700, 800), Inter (400, 500, 600), Kalam (400), JetBrains Mono, all self-hosted as Latin-subset woff2 with `font-display: swap`; no Google Fonts requests. Scale: hero 56/60, h2 36/42, h3 22/28, body 18/28, caption 13/18; mobile hero 38/44.
- **Keycaps**: CSS exactly as 5.6: face colour, `box-shadow: 0 4px 0 0 <700>, 0 6px 12px rgba(27,34,64,.10)`, 1.5 px `graphite` border, `:hover` lightens 4%, `:active` moves 3 px down and shrinks the lip to 1 px in 80 ms, release spring via a CSS `linear()` curve from `gen_tokens.py`. Visible `:focus-visible` ring.
- **Stickers and tape**: screenshots and badges get the white die-cut edge and outline; one tape strip in the hero only.
- **Highlighter**: headline keywords use a skewed `linear-gradient` background at 35% that draws in from left on load.
- **Illustrations**: the same riso SVGs as the apps, inline, with the 2 px fill offset.
- **Motion**: hero words pop in with a 60 ms stagger; counters roll per digit; stickers straighten toward 0° on hover with a spring; feature rows fade up 16 px when scrolled into view (IntersectionObserver). All of it switches to simple fades under `prefers-reduced-motion`.
- **Build**: Astro static output, plain CSS, under 6 KB of vanilla JavaScript (OS detection, counters, carousel, FAQ). Every page under 300 KB before screenshots; images as AVIF with WebP fallback. Lighthouse 95+ on performance, accessibility and best practices; contrast checked by `tools/contrast.py`.
- **Screenshots**: generated by the apps' UI tests in Day mode with a demo Practice profile (the Room is never in any screenshot), so the site always matches the current version.

### 26.5 Copy tone
Friendly, direct, student to student, Indian English, short sentences, no hype words ("revolutionary", "AI-powered"), no exam-anxiety pressure. Numbers are always real. Example feature copy: "Pick a chapter, filter by year, and solve the questions NTA actually asked. Every one has a full solution."

### 26.6 Install walkthrough pages
- **Mac** (`/download/mac`), each step with a real macOS 26 screenshot inside a sticker frame and a numbered keycap badge:
  1. Open `Rankwise-1.4.2.dmg` and drag Rankwise onto Applications.
  2. Open Rankwise from Applications. macOS says it can't verify the app. Choose **Done**.
  3. Open System Settings > Privacy & Security, scroll to Security, choose **Open Anyway**, enter your Mac password.
  4. Choose **Open**. You only do this once; updates install by themselves.
  A "Why does this happen?" fold explains notarisation in two sentences.
- **Android** (`/download/android`):
  1. Tap Download. If Chrome says the file might be harmful, tap **Download anyway**.
  2. Open the file. If your phone says it can't install apps from this source, tap **Settings**, turn on **Allow from this source**, go back and tap **Install**.
  3. If Play Protect says the app is unrecognised, tap **More details** > **Install anyway**.
  4. Open Rankwise and allow study reminders.
- These pages describe only the standard steps every sideloaded app goes through. They never mention parental controls, supervision or ways around any restriction.

### 26.7 Metadata, privacy and "nothing else on the site"
- `<title>`: "Rankwise · JEE Main practice for Mac and Android". Description: "Chapter-wise previous-year questions, mock tests and formula sheets for JEE Main. Free, offline, no ads." Open Graph image: the hero sticker composition.
- `noindex, nofollow` on every page and `Disallow: /` in `robots.txt`: the site is reached only by its link and never shows up in search.
- No analytics, no cookies, no third-party requests of any kind (fonts, scripts, images all self-hosted); Vercel Web Analytics off.
- Banned-word check: `tools/site_check.sh` scans the built site, file names, alt text, metadata, the appcast, `android.json`, release notes and the GitHub release text for a list of words (chat, message, messaging, room, secret, private chat, hidden, partner, couple, love, wipe, panic, pair, encrypted chat, and their Hindi and Telugu transliterations) and fails the release if any appears. Words like "privacy" on the privacy page are allow-listed.
- **Test**: run `site_check.sh`; open the site with DevTools Network: only the site's own domain and the GitHub release host appear.

---

## 27. Risks raised on the call, with researched fixes (final)

Each item: the risk in plain words, then the decided fix, then where the detail lives.

### 27.1 Someone opens the app, checks notifications or looks at recent apps
- **Fix**: the app opens to Practice only; the Room has no button, menu, icon or setting anywhere (7.1); a wrong PIN looks exactly like a wrong answer (7.2); auto-lock after 1, 2 or 5 minutes and instant quick hide (7.3, 7.4); every ping is a study-style notification from one "Study reminders" channel, and only the two of you know the cue word (14); recents, Mission Control, ⌘Tab and screenshots show Practice or a blur (16, rows 1, 13, 19).
- **Test**: hand the unlocked Mac and phone to someone for 10 minutes; they find only a study app.

### 27.2 A device is taken or wiped
- **Fix**: on the taken device the Room is an encrypted database whose key is wrapped by the PIN through Argon2id and the Secure Enclave or Android Keystore (7.2, 13), so without the PIN nothing is readable; a sixth wrong PIN in a row and the wipe PIN both erase everything everywhere (7.2, 7.2a, 17). If a device is wiped or reset, nothing of the Room survives on it, and every other linked device keeps the full history and keeps working (17A.1). Cutting a found device off is 27.9.

### 27.3 Someone gets the Firebase project details (they are inside every app file)
- **Fact**: Firebase API keys and project IDs are not secrets; anyone can pull them out of an APK. Security comes from the rules and from the encryption.
- **Fix**: rules deny everything by default and allow a device only under its own pair after it is registered through a valid, unexpired invite (9.3); strangers can create anonymous accounts but can read and write nothing, not even `/u`; writes are size-checked so nobody can fill the 1 GB with junk; all content is end-to-end encrypted, so even a full database dump is unreadable (8). In Google Cloud console, the API keys are restricted to the Firebase Auth and Realtime Database APIs, and the Android key to the package name and release certificate fingerprint. Firebase App Check is **not** used: its providers need either the paid Apple Developer Program (App Attest) or Play-distributed apps (Play Integrity), and neither applies.
- **Test**: the emulator rules tests include "stranger with the real config and an anonymous account is denied every path" (9.3).

### 27.4 Not enough time to test on real devices in one day
- **Fix**: most testing runs without devices: crypto vectors, Firebase Emulator Suite, two Room instances on one Mac (a debug-only `--profile B` launch flag gives the second instance its own data folder and Firebase account), and an Android emulator. Real devices get one scripted 20-minute smoke test at the end of the day (`docs/SMOKE.md`, section 28 phase 12): install from the website on his Mac, her Mac and her phone; pair; send text, photo and voice note both ways; check a disguised notification on each; lock and unlock; unlink and relink one device. Anything that fails goes into `REPORT.md` and is fixed through the Health page loop (24).

### 27.5 Running out of time: what gets dropped first
- **Fix**: the cut order in section 23, applied mechanically by section 28: first listen together, countdowns, scheduled messages; then GIFs and videos; then calls; then the Android app moves to the next session. Never cut: the disguise, encryption, the panic wipe, the Health page and updates, because those are what let the app be fixed later without you.

### 27.6 The disguise has to actually work as a study app
- **Fix**: Practice is a real product, not a shell: about 600 JEE Main previous-year questions imported from NTA's papers and official answer keys, 100 JEE Advanced, 300 originals, each with a full solution, checked by `verify_questions.py` (answer key matches, LaTeX renders, options unique); four full mocks in the real pattern (75 questions, 3 hours, +4/−1 on MCQs, no negative marking on numericals); formula sheets for all 54 units; honest analytics and streaks built only from real use (6.3 to 6.7). First launch starts with a diagnostic, never fake history (6.5).
- **Test**: a UI test solves a full chapter set and a mock and checks every score against the answer key; a person who doesn't know the secret uses it for 10 minutes and finds nothing odd.

### 27.7 Parental controls and device supervision
- **Decision**: supervised devices are out of scope. If a device is managed by Google Family Link, macOS Screen Time content restrictions, or school or work device management, the app makes no attempt to bypass, hide from or disable those controls, and the spec contains no such feature. If a supervised phone blocks or asks a parent to approve installing apps from outside the Play Store, that is the expected result. The install steps covered by this spec are only the standard ones every user sees: Gatekeeper's Open Anyway on Mac and the "install unknown apps" permission on Android (19.2, 19.3, 26.6).

### 27.8 Leaks outside the app (keyboards, gallery, backups, notification history and more)
- **Fix**: section 16 rows 1 to 28, each with a test. Researched additions in this version: Universal Clipboard blocked with `.currentHostOnly`; media never written to Photos, Gallery or Downloads; Android cloud backup and device transfer excluded with `dataExtractionRules`; notification history holds only study text; voice notes never appear in lock-screen or headphone "now playing" controls; Circle to Search, Gemini and content capture see a blank Room; Gboard clipboard skips sensitive clips; no share-sheet targets; no drag-out of media on Mac.

### 27.9 One device of the twelve is found: cut it off from another device
- **Fix**: from any of your other linked devices, Room settings > Devices > that device > **Remove and erase**. In one step:
  1. Your device signs a revocation; the device's certificate is deleted from `/p/{pid}/k`, and the rules deny that device's account every read and write from that moment.
  2. Your other devices and hers rotate the day key immediately (8.2), so even a copy of the device's old keys can't read anything sent afterwards.
  3. A signed erase command waits in that device's mailbox; the next time it connects, it verifies the signature, crypto-shreds its Room keys and database, and returns to Practice-only with no trace (like 17.4, but only for that device; everyone else keeps chatting).
  4. If the device never connects again, its Room stays encrypted behind the PIN and Secure Enclave or Keystore key (27.2).
  5. Both of you see a timeline notice "A device was removed" (25-style system notice, 11.25).
- This is the normal unlink with an immediate key rotation, not a recovery feature.
- **Test**: link three devices, remove one while it is offline, send 10 messages, bring it back online: it erases its Room within 5 seconds of connecting and can decrypt none of the 10.

---

## 28. Build plan for Claude Code (follow from start to finish)

Rules for the whole build:
- Every decision in this spec is final. Never ask Kira to choose between options; if something is truly impossible, pick the closest option that keeps the disguise and security intact, and log it in `REPORT.md`.
- Ask Kira only for the actions in the "Kira does" column, at the phase where they are needed, in one short message, and keep working on anything not blocked by them.
- After each phase: run all tests, commit, tag (`phase-N`), append one paragraph to `PROGRESS.md` (what was built, test counts, anything logged). Never weaken or delete a test to make it pass.
- "Measure and report" items go into `REPORT.md` with the measured result.

| Phase | Build | Must pass before moving on | Kira does (only at this point) |
|---|---|---|---|
| 0 | Read the whole spec. Create the repo layout (0.1), `shared/design/tokens.json`, `gen_tokens.py`, `contrast.py`, `make_grain.py`, CI script | Tokens generate for Swift, Kotlin and CSS; contrast check passes | Create the private GitHub repo `rankwise`; install Xcode and add the Apple ID as a Personal Team |
| 1 | Mac app shell: XcodeGen project, Practice sidebar and Today, keycaps, cards, stickers, grain, motion tokens, the design sheet (5.12 item 13) | Checklist 5.12 items 1, 2, 3, 5, 8, 9; design sheet screenshots in Day and Night saved to `docs/review/` | Glance at the screenshots if around (optional; the build does not wait) |
| 2 | Practice content: syllabus, PYQ importer, verifier, 1,000 questions (start with 300 originals + whatever imports cleanly), formula sheets, practice, mock test, stats, streaks, reminders | `verify_questions.py` passes; a full mock can be taken and scored correctly (27.6 test) | Nothing |
| 3 | Crypto core in Swift (and Kotlin if time allows) with shared vectors | All vectors pass | Nothing |
| 4 | Firebase: rules, emulator tests, delivery, delete after delivery, receipts, presence, typing, meter and saver mode | 9.3 stranger test, 9.4 delivery tests, 27.3 test | Create the separate Google account and the Firebase project, enable Anonymous auth, create the database in asia-southeast1, add the apps and download the two config files, run `firebase login` (21 items 1, 2) |
| 5 | Hidden entry, PINs (Room, decoy, wipe PIN), wrong-PIN counter storage, auto-lock, quick hide | 7.1 to 7.4 tests; 7.2a tests 1, 3, 4, 5, 6 (with the wipe stubbed until phase 9) | Nothing |
| 6 | Room on Mac: list, bubbles, gradient, composer, send and receive with every micro-interaction in 5.8, ticks, replies, reactions, edit, unsend, search, emoji, offline queue, jump to latest | Section 11 tests; 60 fps with 10 million rows (18); design sheet screenshots refreshed | Nothing |
| 7 | Pairing with safety code and consent, recovery phrase, linking up to 6 devices, unlinking and Remove and erase (27.9), peer sync | 3 devices per person stay identical; 27.9 test | Nothing (tested with two local profiles) |
| 8 | Disguised notifications | Section 14 tests | Nothing |
| 9 | Panic wipe, silent triggers (wipe PIN, wrong-PIN limit), closed state, self-removal, restore, forgotten PIN | 17.5 and 17A tests; 7.2a test 2; wipe PIN test: entering it shows a correct answer, stays in Practice, and every linked device is wiped | Nothing |
| 10 | Health page with export, `HEALTH.md`, `CLAUDE.md` runbook | 24.8 test | Nothing |
| 11 | Photos and voice notes (direct mode and relay chunks) | Media tests in 11.15, 11.16; leak rows 8, 21, 24, 28 | Nothing |
| 12 | Release pipeline, Sparkle, website (26), first real install and smoke test (27.4) | `site_check.sh` passes; Mac measure-and-report items in 19.2 recorded; `docs/SMOKE.md` run on real devices | Create the GitHub organisation `rankwise-app` and run `gh auth login`; run `vercel login`; generate the Sparkle and Android update keys and store the private keys offline; install the Mac app on his Mac and hers from the site; pair |
| **End of the one-day cut.** If the day ends at or before this line, jump straight to the final step. | | | |
| 13 | Android app to parity with phases 1 to 12, including the `remoteMessaging` foreground service and leak rows 19 to 27 | Same tests on Android; smoke test on her phone | Create the Android release keystore and back it up; create the free limited distribution account and register the app and her phone (19.3); install from the site |
| 14 | Videos, GIFs, scheduled messages, shared notes, countdowns, then calls and listen together, then section 25 features by tier | Each feature's own test | Create the GIPHY key (21 item 3); optional Cloudflare TURN (21 item 9) |
| 15 | Full leak table pass (16) and the 3-hour soak test (18.3) | All 28 leak rows verified; soak passes | Nothing |

### Final step: tell Kira it's done
When the last phase reached today is complete and its tests pass, Claude Code does three things:
1. Posts a macOS notification with neutral wording, `osascript -e 'display notification "Build finished and installed" with title "Rankwise 1.4.2"'`, and plays `/System/Library/Sounds/Glass.aiff`, so Kira hears it even if he's away from the terminal.
2. Writes `DONE.md` in the repo.
3. Prints the same report in the terminal, in this shape, filled in with real values:

```
RANKWISE 1.4.2 IS DONE

What was built: <phases completed, one line each>
Tests: <passed> passed, 0 failed. Soak: <result or "not run yet">.

Install
- Your Mac: already installed from <site>/download/mac (Open Anyway done once).
- Her Mac: send her <site>/download/mac; the page walks her through Open Anyway.
- Her Android phone: <"<site>/download/android" or "next session: phase 13">.
- Pair: on each new device, open Practice, use the entry gesture, set a PIN, scan the code from a linked device, compare the safety code, write down the recovery phrase.

What's left for the next session: <phases not done, in order>
Measured and reported: <each REPORT.md item with its result>
If anything breaks later: open Practice > Settings > About > Diagnostics, export the report, give it to Claude Code with "read CLAUDE.md and fix this" (section 24).
```
