#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."

APP_BUNDLE="/Applications/PixelBudsBar.app"
PLIST="$APP_BUNDLE/Contents/Info.plist"
RES_DIR="$APP_BUNDLE/Contents/Resources"
BIN_SRC=".build/release/PixelBudsBar"
BIN_DST="$APP_BUNDLE/Contents/MacOS/PixelBudsBar"
STATE_FILE=".build_number"
LAST_COMMIT_FILE=".last_changelog_commit"

BASE_VERSION="${BASE_VERSION:-0.2}"

if [[ -f "$STATE_FILE" ]]; then
  BUILD_NUM=$(( $(cat "$STATE_FILE") + 1 ))
else
  BUILD_NUM=1
fi
echo "$BUILD_NUM" > "$STATE_FILE"

MARKETING_VERSION="${BASE_VERSION}.${BUILD_NUM}"
BUILD_TS="$(date '+%d/%m %H:%M')"

# Aggiorna il changelog solo se c'è un nuovo commit salvato (o se il file non esiste)
if git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  HEAD_COMMIT="$(git rev-parse HEAD)"
  PREV_COMMIT="$(cat "$LAST_COMMIT_FILE" 2>/dev/null || echo "")"
  if [[ ! -f "CHANGELOG.md" || "$HEAD_COMMIT" != "$PREV_COMMIT" ]]; then
    ./scripts/update-changelog.sh
    echo "$HEAD_COMMIT" > "$LAST_COMMIT_FILE"
  fi
elif [[ ! -f "CHANGELOG.md" ]]; then
  ./scripts/update-changelog.sh
fi

swift build -c release

killall -9 PixelBudsBar 2>/dev/null || true
cp -f "$BIN_SRC" "$BIN_DST"
chmod +x "$BIN_DST"

mkdir -p "$RES_DIR"
if [[ -f "CHANGELOG.md" ]]; then
  cp -f "CHANGELOG.md" "$RES_DIR/CHANGELOG.md"
fi

if [[ -f "$PLIST" ]]; then
  /usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $MARKETING_VERSION" "$PLIST" 2>/dev/null \
    || /usr/libexec/PlistBuddy -c "Add :CFBundleShortVersionString string $MARKETING_VERSION" "$PLIST"

  /usr/libexec/PlistBuddy -c "Set :CFBundleVersion $BUILD_NUM" "$PLIST" 2>/dev/null \
    || /usr/libexec/PlistBuddy -c "Add :CFBundleVersion string $BUILD_NUM" "$PLIST"

  /usr/libexec/PlistBuddy -c "Set :BuildTimestamp $BUILD_TS" "$PLIST" 2>/dev/null \
    || /usr/libexec/PlistBuddy -c "Add :BuildTimestamp string $BUILD_TS" "$PLIST"
fi

/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$APP_BUNDLE" 2>/dev/null || true
touch "$APP_BUNDLE"

open "$APP_BUNDLE"
echo "Aggiornato PixelBudsBar -> v$MARKETING_VERSION (build $BUILD_NUM) · $BUILD_TS"
