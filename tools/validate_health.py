#!/usr/bin/env python3
"""Spec 24.8: every exported health report validates against shared/health.schema.json."""
import json, pathlib, sys
import jsonschema
root = pathlib.Path(__file__).resolve().parent.parent
schema = json.loads((root / "shared/health.schema.json").read_text())
files = [pathlib.Path(p) for p in sys.argv[1:]]
if not files:
    print("no reports given"); sys.exit(1)
for f in files:
    jsonschema.validate(json.loads(f.read_text()), schema, cls=jsonschema.Draft202012Validator)
    print(f"valid: {f.name}")
