"""Writes app/config/firebase.json from the FIREBASE_CONFIG secret, tolerating paste damage
(line breaks, stray characters, a trailing slash). Fails the build if the key or the database
address can't be found, so an app that can never connect is never published. Prints no values."""
import json, os, re, sys

raw = os.environ.get("FIREBASE_CONFIG", "")
key = re.search(r"AIza[0-9A-Za-z_\-]{30,}", raw)
url = re.search(r"https://[A-Za-z0-9\-]+(?:\.[A-Za-z0-9\-]+)*\.(?:firebasedatabase\.app|firebaseio\.com)", raw)
if not key or not url:
    print("FIREBASE_CONFIG: " + ("no API key found. " if not key else "") + ("no database address found." if not url else ""))
    sys.exit(1)
json.dump({"apiKey": key.group(0), "databaseUrl": url.group(0)}, open("app/config/firebase.json", "w"))
print("FIREBASE_CONFIG: key and database address written (" + url.group(0).split("//")[1].split(".")[0] + ")")
