#!/usr/bin/env python3
"""7.1: no user-visible string, class/enum/type name or asset path in the app may contain a word that gives the
private area away. Comments are ignored (they are not in the binary). Words that must be shown are XOR-encoded in
app/lib/margin/words.g.dart. Exit 1 on any hit."""
import re, sys, pathlib
root = pathlib.Path(__file__).resolve().parent.parent
WORDS = re.compile(r"room|chat|message|partner|girlfriend|boyfriend|secret|hidden|lover|romance", re.I)
hits = []
def strip_comments(src):
    src = re.sub(r"/\*.*?\*/", "", src, flags=re.S)
    return "\n".join(re.sub(r"(^|\s)//.*$", "", line) for line in src.splitlines())
for f in sorted((root / "app/lib").rglob("*.dart")):
    # words.g.dart holds the encoded words; bip39_words.g.dart is the fixed public BIP-39 dictionary (2048 words).
    if f.name in ("words.g.dart", "bip39_words.g.dart"):
        continue
    rel = f.relative_to(root)
    if WORDS.search(f.stem):
        hits.append(f"{rel}: file name")
    code = strip_comments(f.read_text())
    for n, line in enumerate(code.splitlines(), 1):
        if line.lstrip().startswith(("import ", "export ", "part ")):
            continue
        for m in re.finditer(r"'(?:[^'\\\n]|\\.)*'|\"(?:[^\"\\\n]|\\.)*\"", line):
            text = re.sub(r"\$\{[^}]*\}|\$\w+", "", m.group(0))  # interpolated names are not text
            if WORDS.search(text):
                hits.append(f"{rel}:{n}: string {m.group(0)}")
        for m in re.finditer(r"\b(?:class|enum|mixin|extension|typedef)\s+(\w+)", line):
            if WORDS.search(m.group(1)):
                hits.append(f"{rel}:{n}: type {m.group(1)}")
for f in sorted((root / "app/assets").rglob("*")) + sorted((root / "app/config").rglob("*")):
    if WORDS.search(str(f.relative_to(root / "app"))):
        hits.append(f"{f.relative_to(root)}: asset path")
for h in hits:
    print(h)
print(f"{len(hits)} hits")
sys.exit(1 if hits else 0)
