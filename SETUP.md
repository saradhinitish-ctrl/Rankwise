# Setup (only you can do these)

These are the steps from spec section 21, in the order the build needs them, with the exact commands. Nothing here goes into git: secrets live in the files listed at the end, which `.gitignore` already excludes.

Do them on your Mac, in the `rankwise` folder.

## 1. Google account and Firebase (needed before the apps can pair)

1. Make a separate Google account used only for this, with a study-sounding name. Turn on 2-Step Verification. (Step 7 needs it too.)
2. Go to console.firebase.google.com. Create a project named "Rankwise Sync" on the free Spark plan, with no card.
3. Authentication: Get started, then Sign-in method, then Anonymous, then Enable.
4. Realtime Database: Create database, location `asia-southeast1`, start in **locked mode**.
5. Project settings, then General. Copy the **Web API key**. From the Realtime Database page, copy the database URL, which looks like `https://rankwise-sync-default-rtdb.asia-southeast1.firebasedatabase.app`.
   **Browser only (no Terminal), for the builds GitHub makes:**
   - Rules: in Realtime Database, open the **Rules** tab, delete what is there, paste the whole of `shared/firebase/database.rules.json` (open it on github.com, then the copy button) and click **Publish**.
   - Config: on github.com, open the repository, then **Settings → Secrets and variables → Actions → New repository secret**. Name: `FIREBASE_CONFIG`. Value: `{ "apiKey": "<web api key>", "databaseUrl": "<database url>" }`. Save. Never paste it into a chat.
   - Rebuild: open the **Actions** tab, choose **build**, then **Run workflow**. About 20 minutes later the new Mac and Android files are on the site, and those copies can connect to each other.

   Steps 6 and 7 below do the same from a Mac's Terminal, for `tools/release.sh`.
6. Make `app/config/firebase.local.json` with those two values:
   ```json
   { "apiKey": "<web api key>", "databaseUrl": "<database url>" }
   ```
7. Deploy the security rules:
   ```bash
   cd shared/firebase && npx firebase login && npx firebase use --add && npx firebase deploy --only database
   ```

The app talks to Firebase over REST, so `GoogleService-Info.plist` and `google-services.json` are not needed. Spec 21 item 2 mentions them, but nothing reads them.

## 2. Signing and update keys

1. **Mac signing.** Open Xcode, then Settings, then Accounts, and add your Apple ID; a Personal Team is created. Then run:
   ```bash
   security find-identity -p codesigning -v
   ```
   Copy the name that starts with `Apple Development:`. That is `RW_SIGN_IDENTITY`. Its expiry date is written to `releases/<version>/certificate-expiry.txt` at each release (19.2 b).
2. **Android release keystore.** Keep a copy on a USB drive. If it is lost, her phone can never take an update again.
   ```bash
   keytool -genkeypair -v -keystore ~/rankwise-keys/rankwise-release.jks -alias rankwise -keyalg RSA -keysize 4096 -validity 36500
   ```
   Then make `app/android/key.properties`:
   ```
   storeFile=/Users/<you>/rankwise-keys/rankwise-release.jks
   storePassword=<password>
   keyAlias=rankwise
   keyPassword=<password>
   ```
3. **Android update key** (signs `android.json`). Keep the file offline, next to the keystore.
   ```bash
   cd app && dart run tool/update_key.dart new ~/rankwise-keys/android.update-key
   ```
4. **Sparkle key** (signs Mac updates). The private half goes into your login keychain. After `cd app/macos && pod install`, run:
   ```bash
   ./Pods/Sparkle/bin/generate_keys
   ```
   It prints the public key: that is `RW_SPARKLE_PUB`. To back up the private half, run `./Pods/Sparkle/bin/generate_keys -x ~/rankwise-keys/sparkle-private-key` and keep that file offline too.

## 3. GitHub and Vercel

1. On github.com, create a free organisation named `rankwise-app`. Your membership is private by default; leave it that way. In it, create a **public** repository named `downloads`, empty.
2. Log the command-line tools in:
   ```bash
   gh auth login
   ```
   ```bash
   cd site && npx vercel login && npx vercel link
   ```
   When asked, make a new project named `rankwise`. Turn **off** Vercel Web Analytics and Speed Insights in the project settings. The site's address, usually `https://rankwiser.vercel.app`, is `RW_SITE`.

## 4. First release

```bash
export RW_SITE=https://rankwiser.vercel.app
export RW_UPDATE_KEY=~/rankwise-keys/android.update-key
export RW_SPARKLE_PUB=<from step 2.4>
export RW_SIGN_IDENTITY="Apple Development: <name> (<team>)"
```
```bash
tools/release.sh --dry-run
```
```bash
tools/release.sh
```

The dry run checks everything without publishing. The real run builds, signs, publishes the GitHub release, writes the update feeds and deploys the site.

## 5. Android Developer Console (limited distribution, 19.3)

This keeps installs and updates working once Android developer verification reaches India (announced for 2027). These steps follow Google's pages as they read on 13 Dec 2026: developer.android.com/developer-verification/guides/limited-distribution and support.google.com/android-developer-console/answer/17131204.

1. Use a Google account with 2-Step Verification on. The one from step 1 works.
2. Sign up at android.google.com/developerconsole and choose a **limited distribution account**. It is free and needs no government ID. You do need:
   - a Google payments profile, which holds your legal name and address
   - a contact email, which is not shown publicly
3. Register the package name `in.rankwise.practice` and add the release key from step 2.2. Only package names never seen on Android can be registered.
4. Devices page, then add her phone and any other Android device you use (up to 50):
   1. Give it a friendly name, for example "Phone 2". Only you see it.
   2. With the phone in hand, scan the QR code shown in the console. Otherwise, send her the link; it expires in 7 days and shows your developer name.
   3. The phone shows an authorization code. Type it into the console and choose **Add device**.
5. If registration isn't available: install and update from your Mac over USB.
   ```bash
   adb install -r Rankwise-<version>.apk
   ```
   Turn USB debugging on for this, then off again afterwards.

## 6. On each device

Install from the site: open Rankwise, allow study reminders, and on Android allow background running. Then pair (the code, the safety check, both agree), write the recovery phrase on paper, and run `docs/SMOKE.md`.

## Files that hold secrets (never commit, back up offline)

| File | What |
|---|---|
| `app/config/firebase.local.json` | Firebase Web API key and database URL |
| `app/android/key.properties` and `rankwise-release.jks` | Android release signing |
| `android.update-key` | Android update-feed signing |
| login keychain (plus the exported `sparkle-private-key`) | Sparkle update signing |
