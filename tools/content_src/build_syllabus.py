import json, pathlib, sys
sys.path.insert(0, str(pathlib.Path(__file__).parent))
from syllabus_data import PHYSICS, CHEMISTRY, MATHS
ROOT = pathlib.Path(__file__).resolve().parents[2]
out = {"exam": "JEE Main 2026", "source": "NTA information bulletin (units and topics), verify against the current bulletin on release day", "subjects": []}
for name, key, units in [("Physics", "physics", PHYSICS), ("Chemistry", "chemistry", CHEMISTRY), ("Mathematics", "maths", MATHS)]:
    out["subjects"].append({"id": key, "name": name, "units": [{"id": u[0], "name": u[1], "topics": u[2], "formulas": u[3]} for u in units]})
(ROOT / "shared/content").mkdir(parents=True, exist_ok=True)
(ROOT / "shared/content/syllabus.json").write_text(json.dumps(out, indent=1, ensure_ascii=False) + "\n")
n = sum(len(s["units"]) for s in out["subjects"])
print("units:", [len(s["units"]) for s in out["subjects"]], "total", n)
