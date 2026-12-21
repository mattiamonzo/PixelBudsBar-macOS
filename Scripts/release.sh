#!/usr/bin/env bash
set -euo pipefail

APP_NAME="PixelBudsBar"
REPO_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_SRC="$REPO_DIR/Resources/$APP_NAME/Info.plist"
APP_DST="/Applications/$APP_NAME.app"
DMG_OUT="$HOME/Desktop/$APP_NAME.dmg"
STAGE_DIR="/tmp/${APP_NAME}-dmg"

cd "$REPO_DIR"

CUR_BUILD=$(/usr/libexec/PlistBuddy -c "Print :CFBundleVersion" "$APP_SRC")
NEW_BUILD=$((CUR_BUILD + 1))
NOW=$(date "+%d/%m %H:%M")

echo "==> Build $NEW_BUILD ($NOW)"
/usr/libexec/PlistBuddy -c "Set :CFBundleVersion $NEW_BUILD" "$APP_SRC"
/usr/libexec/PlistBuddy -c "Set :BuildTimestamp $NOW" "$APP_SRC" 2>/dev/null || \
/usr/libexec/PlistBuddy -c "Add :BuildTimestamp string $NOW" "$APP_SRC"

swift build -c release

killall "$APP_NAME" 2>/dev/null || true
cp "$REPO_DIR/.build/release/$APP_NAME" "$APP_DST/Contents/MacOS/$APP_NAME"
/usr/libexec/PlistBuddy -c "Set :CFBundleVersion $NEW_BUILD" "$APP_DST/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Set :BuildTimestamp $NOW" "$APP_DST/Contents/Info.plist" 2>/dev/null || \
/usr/libexec/PlistBuddy -c "Add :BuildTimestamp string $NOW" "$APP_DST/Contents/Info.plist"

codesign --force --deep --sign - "$APP_DST"

rm -rf "$STAGE_DIR" "$DMG_OUT"
mkdir -p "$STAGE_DIR"
cp -R "$APP_DST" "$STAGE_DIR/"
ln -s /Applications "$STAGE_DIR/Applications"
hdiutil create -volname "$APP_NAME" -srcfolder "$STAGE_DIR" -ov -format UDZO "$DMG_OUT" >/dev/null
rm -rf "$STAGE_DIR"

open -a "$APP_DST"
echo "==> Fatto: $DMG_OUT (build $NEW_BUILD)"
