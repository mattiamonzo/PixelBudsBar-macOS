#!/usr/bin/env python3
import re, sys, shutil, subprocess
from pathlib import Path

SRC = Path(__file__).resolve().parent.parent / "Sources" / "PixelBudsBar"
errors, warnings = [], []
STR = r'"((?:\\.|[^"\\\n])*)"'
# testi italiani voluti (titolo nel popup)
IGNORE = {"Controllo rumore", "Controllo attivo del rumore"}
INTERNAL = {"lastKnownCaseBattery", "lastKnownCaseTime", "pixelBudsBar.reopenSettings", "AppleLanguages"}

_STRIP_COMMENTS = re.compile(r'"(?:\\.|[^"\\\n])*"|//[^\n]*')
def strip_comments(text: str) -> str:
    return _STRIP_COMMENTS.sub(lambda m: m.group(0) if m.group(0).startswith('"') else '', text)

code = {f.name: strip_comments(f.read_text(encoding="utf-8")) for f in SRC.glob("*.swift")}
used = set()
for t in code.values():
    for pat in (r'String\(\s*localized:\s*' + STR,
                r'\b(?:Text|Section|Button|Label|Toggle|Picker)\(\s*' + STR):
        used |= {k for k in re.findall(pat, t) if "\\(" not in k and k}

def marks(s):
    return sorted(re.findall(r'%(?:\d+\$)?(lld|ld|d|@|\.\d+f|%%)', s))

tables = {}
for f in sorted((SRC / "Resources").glob("*.lproj/Localizable.strings")):
    lang = f.parent.name
    if shutil.which("plutil") and subprocess.run(["plutil", "-lint", str(f)], capture_output=True).returncode:
        errors.append(f"{lang}: file non valido")
    tables[lang] = {}
    for k, v in re.findall(r'(?m)^\s*' + STR + r'\s*=\s*' + STR + r'\s*;', f.read_text(encoding="utf-8")):
        if k in tables[lang]:
            warnings.append(f"{lang}: chiave doppia '{k}'")
        tables[lang][k] = v
        if "%" in k and marks(k) != marks(v):
            errors.append(f"{lang}: segnaposto diversi in '{k}'")

every = used.union(*tables.values()) if tables else used
for lang, t in tables.items():
    miss = sorted(every - set(t))
    if miss:
        warnings.append(f"{lang}: {len(miss)} traduzioni mancanti: {', '.join(miss[:5])}")

italian = re.compile(r'\b(il|gli|della|del|tuo|tue|non|sono|controllo|custodia|auricolare|rumore|ricarica|impostazioni|cuffie|batteria|errore)\b', re.I)
for name, t in code.items():
    for s in re.findall(STR, t):
        if italian.search(s) and s not in IGNORE:
            warnings.append(f"{name}: testo italiano fisso '{s[:50]}'")

keys = {}
for name, t in code.items():
    for k in re.findall(r'(?:@AppStorage\(|forKey:\s*)"([^"]+)"', t):
        keys.setdefault(k, set()).add(name)
for k, files in sorted(keys.items()):
    if len(files) < 2 and k not in INTERNAL:
        warnings.append(f"impostazione '{k}' usata solo in {next(iter(files))}")

for w in warnings: print(f"  ⚠ {w}")
for e in errors: print(f"  ✗ {e}")
print(f"── Check: {len(errors)} errori, {len(warnings)} avvisi ──")
sys.exit(1 if errors else 0)
