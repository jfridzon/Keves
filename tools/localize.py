#!/usr/bin/env python3
"""Fills Spanish into the string catalog from tools/translations-es.json.
Run after scripts/sync-strings.sh. Lists any English key that has no Spanish yet."""
import json, pathlib
root = pathlib.Path(__file__).resolve().parent.parent
catalog_path = root / "Shared/Resources/Localizable.xcstrings"
catalog = json.loads(catalog_path.read_text())
es = json.loads((root / "tools/translations-es.json").read_text())
# Drop strings the code no longer uses.
catalog["strings"] = {k: v for k, v in catalog["strings"].items() if v.get("extractionState") != "stale"}
missing = []
for key, entry in catalog["strings"].items():
    if key in es:
        entry.setdefault("localizations", {})["es"] = {"stringUnit": {"state": "translated", "value": es[key]}}
    elif entry.get("shouldTranslate", True):
        missing.append(key)
catalog_path.write_text(json.dumps(catalog, indent=2, ensure_ascii=False, sort_keys=True) + "\n")
print(f"{len(catalog['strings'])} strings, {len(missing)} missing Spanish")
for key in missing:
    print("  missing:", key)
