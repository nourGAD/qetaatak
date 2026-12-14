"""Generate arcade translations from the app's bilingual strings, without runtime network access."""
import ast
import json
import re
import sys
from pathlib import Path
source = Path("lib/l10n/strings.dart").read_text(encoding="utf-8")
quoted = r"'(?:\\.|[^'\\])*'"
pattern = rf"^\s*'(arcade_[a-zA-Z0-9_]+)':\s*\{{'ar':\s*({quoted}),\s*'en':\s*({quoted})\}},"
items = {}
for key, ar, en in re.findall(pattern, source, flags=re.M):
    if key in items:
        raise ValueError(f"Duplicate arcade key: {key}")
    items[key] = {"ar": ast.literal_eval(ar), "en": ast.literal_eval(en)}
if len(items) < 40:
    raise ValueError("Incomplete arcade translations")
dest = Path(sys.argv[1])
dest.parent.mkdir(parents=True, exist_ok=True)
dest.write_text("window.QETAATAK_ARCADE_STRINGS = " + json.dumps(items, ensure_ascii=False) + ";\n", encoding="utf-8")
