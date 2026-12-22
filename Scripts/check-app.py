#!/usr/bin/env python3
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SRC_DIR = ROOT / "Sources" / "PixelBudsBar"
RES_DIR = SRC_DIR / "Resources"

warnings = 0

def warn(msg: str):
    global warnings
    warnings += 1
    print(f"  ⚠ {msg}")

print("── PixelBudsBar pre-flight checks ──")

swift_files = sorted(SRC_DIR.glob("*.swift"))
swift_contents = {f.name: f.read_text(encoding="utf-8") for f in swift_files}

# 1. Check localizzazioni
key_pattern = re.compile(r'String\(\s*localized:\s*"((?:\\.|[^"\\])*)"')
used_keys = set()
for name, text in swift_contents.items():
    for m in key_pattern.finditer(text):
        k = m.group(1)
        if r"\(" in k:
            continue
        used_keys.add(k)

entry_pattern = re.compile(r'^"((?:\\.|[^"\\])*)"\s*=', re.MULTILINE)
bad_placeholder = re.compile(r'"[^"]*%@%[^"]*"')

loc_missing = 0
for sf in sorted(RES_DIR.glob("*.lproj/Localizable.strings")):
    lang = sf.parent.name
    content = sf.read_text(encoding="utf-8")
    present = set(entry_pattern.findall(content))
    missing = sorted(used_keys - present)
    if missing:
        loc_missing += len(missing)
        warn(f"[{lang}] {len(missing)} chiavi mancanti (es. \"{missing[0]}\")")
    if bad_placeholder.search(content):
        warn(f"[{lang}] trovato placeholder rotto '%@%' (usa '%lld%%' o '%@%%')")

if loc_missing == 0:
    print("  ✓ Localizzazioni: tutte le chiavi statiche presenti in tutte le lingue.")

# 2. Check chiavi UserDefaults / @AppStorage slegate
internal_keys = {
    "lastKnownCaseBattery",
    "lastKnownCaseTime",
    "pixelBudsBar.reopenSettings",
    "AppleLanguages",
}
key_literal_re = re.compile(r'(?:@AppStorage\(|forKey:\s*)"([^"]+)"')
key_usage = {}  # key -> set of filenames
for name, text in swift_contents.items():
    for m in key_literal_re.finditer(text):
        k = m.group(1)
        if k in internal_keys:
            continue
        key_usage.setdefault(k, set()).add(name)

orphan_keys = 0
for k, files in sorted(key_usage.items()):
    if len(files) < 2:
        orphan_keys += 1
        warn(f"Chiave UserDefaults '{k}' usata solo in {next(iter(files))} (possibile toggle slegato)")

if orphan_keys == 0:
    print("  ✓ Impostazioni/Toggle: tutte le chiavi UserDefaults sono collegate tra più file.")

# 3. Check notifiche batteria
notifier = swift_contents.get("LowBatteryNotifier.swift", "")
settings = swift_contents.get("SettingsView.swift", "")
app_del = swift_contents.get("AppDelegate.swift", "")

if "caseLowThreshold" in notifier:
    warn("LowBatteryNotifier.swift contiene ancora 'caseLowThreshold' hardcoded")
elif "case at 49%" in settings or "custodia al 49%" in settings:
    warn("SettingsView.swift cita ancora il vecchio 49% per la custodia")
else:
    print("  ✓ Notifiche: soglia custodia allineata alle Impostazioni.")

if '"monochromeStyle"' in settings and '"monochromeStyle"' not in app_del:
    warn("AppDelegate.swift non osserva/usa 'monochromeStyle'")
elif "monochromeStyle" in app_del:
    print("  ✓ Menu bar: 'monochromeStyle' collegato ad AppDelegate.")

print(f"── Fine check: {warnings} avvisi ──\n")
