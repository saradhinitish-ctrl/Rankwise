# Progress

## Phase 0 (tag phase-0)
Repo layout, `shared/design/tokens.json` (Day and Night palettes, spacing, radii, keycaps, springs, type), `tools/gen_tokens.py` (Dart tokens and website CSS with spring curves as CSS `linear()`), `tools/contrast.py` (33 pairs, all pass), `tools/make_grain.py` (16.7 KB), `tools/ci.sh`. Swift/Kotlin token files in the spec are replaced by Dart, because section 4 makes Flutter final.

## Phase 3 (crypto core) and Phase 4a (Firebase rules), tag phase-3-4a
Dart crypto core in `app/lib/crypto/`: BIP-39 phrase, person root, device certificates, signed day keys, pair root, daily re-key, send and receive chains with skipped keys, bundles (compress, pad to 64, ChaCha20-Poly1305 with bound AAD), 64 KB media chunks, safety code, Argon2id PIN vault, MAC-signed wrong-PIN counter. 25 Dart tests plus 24 independent checks of `shared/vectors/*.json` with Python's `cryptography` library, all passing. Firebase RTDB rules (`shared/firebase/database.rules.json`) with 18 emulator tests: stranger denied everywhere, invite-gated join, two-person lock, 12-device cap, mailbox rules, wipe tombstone. Logged deviations are in REPORT.md.

## Phase 4b/4c and Phase 5/9 core (tags phase-4b, phase-5-9-core)
Dart Firebase client (anonymous auth, RTDB REST, SSE with watchdog and backoff), mailbox messenger (bundle per recipient device, delete after delivery, idempotent by message id, retryable deletes), signals (receipt cursor coalescing, presence, typing heartbeat, usage meter with Pacific-time month, saver policy). Entry gate (7.1, 7.2, 7.2a): one Argon2 stretch for Room, decoy and wipe PIN checks, counter saved before the check in two places, tamper means limit, silent wipe coordinator (17.2 to 17.5) with signed commands. 54 unit tests plus 20 emulator tests, all passing.

Phase 2 (partial): syllabus.json (54 units with formula sheets) and 162 original questions built by tools/content_src/build_questions.py, verified by tools/verify_questions.py (wired into ci.sh). Shortfall against the 1,000-question target is logged in REPORT.md. Mocks, diagnostic test and more questions remain.
