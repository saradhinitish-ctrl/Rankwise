# Smoke test on real devices (27.4, about 20 minutes)

Run after each release that changes the private area, on his Mac, her Mac and her phone, from the website build (not a debug build). Tick each line. Anything that fails goes into `REPORT.md` with the device and time. Then fix it through the Health page loop (`CLAUDE.md`).

Date: ____  Version: ____  Devices: his Mac (macOS __), her Mac (macOS __), her phone (__ , Android __)

## Install (5 min)
- [ ] His Mac: download from the site. The DMG opens; drag to Applications; Done; Open Anyway; Open. Practice shows Today.
- [ ] Her Mac: the same. The second Mac shows no extra prompt beyond the one Open Anyway.
- [ ] Her Mac, opened straight from Downloads: the "Move Rankwise to Applications" sheet appears and the move relaunches.
- [ ] Her phone: download in Chrome; Download anyway; allow this source; Install; Play Protect "Install anyway" if asked; allow study reminders; allow background running.
- [ ] The Practice screens look right on all three (Day and Night). Nothing anywhere mentions anything but study.

## Pair (5 min)
- [ ] His Mac invites; her phone joins with the code; the safety digits match on both; both agree; the recovery phrase is shown and written down.
- [ ] Her Mac joins as her second device. The devices sheet shows 2 + 1, and labels read "your Mac" and "their phone".

## Both ways (5 min)
- [ ] Text: his Mac to her phone, and her phone to his Mac. Both arrive in under 3 seconds, in order, and her Mac shows the same.
- [ ] Photo: send a recent camera photo each way. The preview shows at once and the full photo fills in without the list jumping. Saving it shows the warning.
- [ ] Voice note: record about 10 s each way. It plays, the speed changes, and pulling out headphones pauses it.
- [ ] Notification: lock her phone and send from his Mac. The notification reads as a study reminder: no name, no text, no count. Repeat for his Mac with the window closed.

## Lock and devices (5 min)
- [ ] Lock on each device: the area closes to the exact Practice screen. Unlock with the PIN and the gesture (⌥Return on the Mac, a 1-second hold on Check on Android).
- [ ] A wrong PIN is just a wrong answer.
- [ ] Unlink her Mac from his Mac's devices sheet: it closes and its private folder is gone. Relink it with a new code; history comes back from the sealed copy.
- [ ] Health page (Devices, then Health): every device row is green or hollow, with no red. Export a report and check that `health-<date>.md` names no device and no person.

## Updates (after the next patch release only)
- [ ] Mac: within a day, Sparkle shows "A new version of Rankwise is available". Install and Relaunch opens with no new Gatekeeper prompt (19.2 a).
- [ ] Phone: within a day, the "Rankwise x.y.z is ready" card appears; one tap on Update; the system sheet asks once; the app reopens on the new version.

Result: ____ passed / ____ failed. Notes:
