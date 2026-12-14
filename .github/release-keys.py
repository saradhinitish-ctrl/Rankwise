"""Unpacks the RELEASE_KEYS secret (JSON: update, keystore, password, alias) for one build job. Prints no values.
   update    base64 Ed25519 seed: signs android.json and the Mac DMG (Sparkle's EdDSA); written to $RUNNER_TEMP/update.key
   keystore  base64 PKCS12 Android keystore; with --android, written to app/android/rankwise-release.jks + key.properties
Without the secret the apps still build, but they carry no update key, so they never check for updates."""
import base64, json, os, sys

raw = os.environ.get("RELEASE_KEYS", "").strip()
if not raw:
    print("RELEASE_KEYS not set: this build won't check for updates")
    sys.exit(0)
k = json.loads(raw)
tmp = os.environ["RUNNER_TEMP"]
with open(os.path.join(tmp, "update.key"), "w") as f:
    f.write(k["update"])
if "--android" in sys.argv:
    open("app/android/rankwise-release.jks", "wb").write(base64.b64decode(k["keystore"]))
    with open("app/android/key.properties", "w") as f:
        f.write(f"storeFile=../rankwise-release.jks\nstorePassword={k['password']}\nkeyAlias={k['alias']}\nkeyPassword={k['password']}\n")
print("RELEASE_KEYS unpacked" + (" (update key and Android keystore)" if "--android" in sys.argv else " (update key)"))
