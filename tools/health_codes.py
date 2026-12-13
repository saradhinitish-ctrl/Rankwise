#!/usr/bin/env python3
"""Spec 24.6: fail if the app can emit an error code that HEALTH.md does not list."""
import pathlib, re, sys
root = pathlib.Path(__file__).resolve().parent.parent
listed = set(re.findall(r"^## ([A-Z][A-Z0-9]{1,2}-\d{3})$", (root / "HEALTH.md").read_text(), re.M))
used = set()
for f in (root / "app/lib").rglob("*.dart"):
    used |= set(re.findall(r"'([A-Z][A-Z0-9]{1,2}-\d{3})'", f.read_text()))
missing = sorted(used - listed)
print(f"{len(used)} codes in the app, {len(listed)} in HEALTH.md")
if missing:
    print("missing from HEALTH.md:", ", ".join(missing))
    sys.exit(1)
