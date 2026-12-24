#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
NEW="build/PixelBudsBar.app"
OLD="build/PixelBudsBar.prev.app"
DEST="/Applications/PixelBudsBar.app"
LOG="build/build.log"
mkdir -p build

plutil -lint Resources/PixelBudsBar/Info.plist
./Scripts/build-app.sh 2>&1 | tee "$LOG"
codesign --verify --deep --strict "$NEW"

if [[ -d "$DEST" ]]; then rm -rf "$OLD"; cp -R "$DEST" "$OLD"; fi
pkill -x PixelBudsBar || true
for _ in {1..10}; do
    pgrep -x PixelBudsBar >/dev/null || break
    sleep 0.5
done
rm -rf "$DEST"
cp -R "$NEW" "$DEST"
open "$DEST" || true
for _ in {1..20}; do
    pgrep -x PixelBudsBar >/dev/null && break
    sleep 0.5
done

echo "── Warning di compilazione ──"
grep 'warning:' "$LOG" | sort -u || echo "nessuno"

if pgrep -x PixelBudsBar >/dev/null; then
    echo "✓ App installata e in esecuzione"
else
    echo "✗ L'app si è chiusa all'avvio"
    if [[ -d "$OLD" ]]; then
        rm -rf "$DEST"; cp -R "$OLD" "$DEST"; open "$DEST"
        echo "→ Ripristinata la versione precedente"
    fi
    exit 1
fi
