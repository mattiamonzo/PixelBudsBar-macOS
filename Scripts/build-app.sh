#!/usr/bin/env bash
# Build PixelBudsBar.app and (optionally) a notarized .dmg ready for distribution.
#
# Usage:
#   ./Scripts/build-app.sh          # release build (default)
#   ./Scripts/build-app.sh --debug  # debug build for local development
#
# Environment variables (all optional; omitting them gives a local/ad-hoc build):
#   CODESIGN_IDENTITY   Developer ID Application identity string,
#                       e.g. "Developer ID Application: Your Name (TEAMID)"
#   NOTARIZE_APPLE_ID   Apple ID e-mail for notarytool
#   NOTARIZE_TEAM_ID    10-character Apple Developer Team ID
#   NOTARIZE_PASSWORD   App-specific password for notarytool
#
# Outputs:
#   build/PixelBudsBar.app          — always produced
#   build/PixelBudsBar.dmg          — produced when CODESIGN_IDENTITY is set
#
set -euo pipefail
cd "$(dirname "$0")/.."
ROOT="$PWD"

CONFIG="release"
RUN_AFTER=0
for arg in "$@"; do
    case "$arg" in
        --debug) CONFIG="debug" ;;
        --run)   RUN_AFTER=1 ;;
    esac
done

IDENTITY="${CODESIGN_IDENTITY:-}"
ENTITLEMENTS="$ROOT/Resources/PixelBudsBar/PixelBudsBar.entitlements"
APP_DIR="$ROOT/build/PixelBudsBar.app"
DMG_PATH="$ROOT/build/PixelBudsBar.dmg"

# ── 0. Pre-flight checks (exits non-zero on errors) ───────────────────────────
if [[ -f "$ROOT/Scripts/check-app.py" ]]; then
    python3 "$ROOT/Scripts/check-app.py"
fi

# ── 1. Build ──────────────────────────────────────────────────────────────────
echo "→ Building PixelBudsBar ($CONFIG)…"
swift build -c "$CONFIG" --product PixelBudsBar

BIN_PATH="$(swift build -c "$CONFIG" --product PixelBudsBar --show-bin-path)/PixelBudsBar"
[[ -x "$BIN_PATH" ]] || { echo "✗ Binary not found at $BIN_PATH"; exit 1; }

# ── 2. Assemble .app skeleton ─────────────────────────────────────────────────
echo "→ Assembling ${APP_DIR}…"
rm -rf "$APP_DIR"
mkdir -p "$APP_DIR/Contents/MacOS"
mkdir -p "$APP_DIR/Contents/Resources"

cp "$BIN_PATH" "$APP_DIR/Contents/MacOS/PixelBudsBar"
if [[ "$CONFIG" == "release" ]]; then strip -x "$APP_DIR/Contents/MacOS/PixelBudsBar"; fi

# Embed Sparkle.framework and add @rpath so dyld finds it at runtime
SPARKLE_FW="$ROOT/.build/artifacts/sparkle/Sparkle/Sparkle.xcframework/macos-arm64_x86_64/Sparkle.framework"
if [[ -d "$SPARKLE_FW" ]]; then
    echo "→ Embedding Sparkle.framework…"
    mkdir -p "$APP_DIR/Contents/Frameworks"
    cp -R "$SPARKLE_FW" "$APP_DIR/Contents/Frameworks/"
    install_name_tool -add_rpath "@executable_path/../Frameworks" "$APP_DIR/Contents/MacOS/PixelBudsBar" 2>/dev/null || true
else
    echo "✗ Sparkle.framework non trovato in $SPARKLE_FW"
    exit 1
fi

# Copy the SPM resource bundles (localisation strings and other target
# resources) for the app target *and* its dependencies — KeyboardShortcuts
# ships its strings this way and its Bundle.module calls fatalError() when the
# bundle is missing. SPM places them next to the binary in the build output
# directory; Bundle.main looks for them inside Contents/Resources/ at runtime.
BIN_DIR="$(dirname "$BIN_PATH")"
for RESOURCE_BUNDLE in "$BIN_DIR"/*.bundle; do
    [[ -d "$RESOURCE_BUNDLE" ]] || { echo "  ⚠ No SPM resource bundles in $BIN_DIR — localisations may be missing"; break; }
    echo "→ Copying $(basename "$RESOURCE_BUNDLE")…"
    cp -R "$RESOURCE_BUNDLE" "$APP_DIR/Contents/Resources/"
done
cp "$ROOT/Resources/PixelBudsBar/Info.plist" "$APP_DIR/Contents/Info.plist"
BUILD_NUM_FILE="$ROOT/.build-number"
if [[ -f "$BUILD_NUM_FILE" ]]; then
    BUILD_NUM=$(( $(cat "$BUILD_NUM_FILE") + 1 ))
else
    BUILD_NUM=6
fi
echo "$BUILD_NUM" > "$BUILD_NUM_FILE"
BUILD_TS="$(date '+%d/%m/%Y %H:%M')"
/usr/libexec/PlistBuddy -c "Set :CFBundleVersion $BUILD_NUM" "$APP_DIR/Contents/Info.plist" 2>/dev/null     || /usr/libexec/PlistBuddy -c "Add :CFBundleVersion string $BUILD_NUM" "$APP_DIR/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Delete :BuildTimestamp" "$APP_DIR/Contents/Info.plist" 2>/dev/null || true
/usr/libexec/PlistBuddy -c "Add :BuildTimestamp string $BUILD_TS" "$APP_DIR/Contents/Info.plist"
echo "→ Build #$BUILD_NUM ($BUILD_TS)"

for f in "$ROOT/Sources/PixelBudsBar/Resources"/*; do
    [[ -e "$f" ]] || continue
    if [[ -d "$f" ]]; then
        cp -R "$f" "$APP_DIR/Contents/Resources/"
    else
        cp "$f" "$APP_DIR/Contents/Resources/"
    fi
done

# ── 3. Generate AppIcon.icns ──────────────────────────────────────────────────
ICON_SRC="$ROOT/Resources/PixelBudsBar/icon-source.png"
ICON_CACHE="$ROOT/build/AppIcon.icns"
if [[ -f "$ICON_SRC" ]]; then
    if [[ ! -f "$ICON_CACHE" || "$ICON_SRC" -nt "$ICON_CACHE" ]]; then
        echo "→ Building AppIcon.icns (cache miss)…"
        ICONSET_DIR="$(mktemp -d)/AppIcon.iconset"
        mkdir -p "$ICONSET_DIR" "$ROOT/build"
        for size in 16 32 128 256 512; do
            sips -z "$size" "$size"         "$ICON_SRC" --out "$ICONSET_DIR/icon_${size}x${size}.png"    >/dev/null
            sips -z $((size*2)) $((size*2)) "$ICON_SRC" --out "$ICONSET_DIR/icon_${size}x${size}@2x.png" >/dev/null
        done
        iconutil -c icns "$ICONSET_DIR" -o "$ICON_CACHE"
        rm -rf "$ICONSET_DIR"
    else
        echo "→ Reusing cached AppIcon.icns…"
    fi
    cp "$ICON_CACHE" "$APP_DIR/Contents/Resources/AppIcon.icns"
fi

# ── 4. Code-sign ──────────────────────────────────────────────────────────────
SIGN_ID="${IDENTITY:--}"
SPARKLE_IN_APP="$APP_DIR/Contents/Frameworks/Sparkle.framework"

sign_sparkle() {
    local opts=(--force --sign "$SIGN_ID")
    if [[ -n "$IDENTITY" ]]; then opts+=(--options runtime); fi
    if [[ -d "$SPARKLE_IN_APP" ]]; then
        for helper in \
            "$SPARKLE_IN_APP/Versions/B/XPCServices/Installer.xpc" \
            "$SPARKLE_IN_APP/Versions/B/XPCServices/Downloader.xpc" \
            "$SPARKLE_IN_APP/Versions/B/Updater.app" \
            "$SPARKLE_IN_APP/Versions/B/Autoupdate" \
            "$SPARKLE_IN_APP"; do
            if [[ -e "$helper" ]]; then
                codesign "${opts[@]}" "$helper"
            fi
        done
    fi
}

if [[ -n "$IDENTITY" ]]; then
    echo "→ Signing with Developer ID: $IDENTITY"
    sign_sparkle
    codesign --force \
             --options runtime \
             --entitlements "$ENTITLEMENTS" \
             --sign "$IDENTITY" \
             "$APP_DIR"
else
    echo "→ Ad-hoc signing (local use only; set CODESIGN_IDENTITY for a release build)…"
    sign_sparkle
    # Entitlements apply to local builds too, so the sandbox is always on.
    codesign --force \
             --entitlements "$ENTITLEMENTS" \
             --sign - \
             "$APP_DIR"
fi

echo "✓ Built $APP_DIR"

# ── 5. Create DMG (release builds with a real identity only) ──────────────────
if [[ -z "$IDENTITY" ]]; then
    echo ""
    if [[ "$RUN_AFTER" -eq 1 ]]; then
        echo "→ Restarting PixelBudsBar…"
        pkill -x PixelBudsBar 2>/dev/null || true
        open -n "$APP_DIR"
    else
        echo "  Run it with:    open '$APP_DIR'"
        echo "  Or pass --run to relaunch automatically."
    fi
    exit 0
fi

echo "→ Creating DMG…"
rm -f "$DMG_PATH"

# Temporary uncompressed image so we can set the background / layout.
TMP_DMG="$ROOT/build/tmp_pixelbudsbar.dmg"
rm -f "$TMP_DMG"

hdiutil create \
    -volname "Pixel Buds Bar" \
    -srcfolder "$APP_DIR" \
    -ov -format UDRW \
    "$TMP_DMG"

# Mount, add Applications symlink, unmount.
MOUNT_DIR="$(mktemp -d)"
hdiutil attach "$TMP_DMG" -mountpoint "$MOUNT_DIR" -nobrowse -quiet
ln -s /Applications "$MOUNT_DIR/Applications"
hdiutil detach "$MOUNT_DIR" -quiet
rm -rf "$MOUNT_DIR"

# Convert to compressed read-only.
hdiutil convert "$TMP_DMG" -format UDZO -o "$DMG_PATH"
rm -f "$TMP_DMG"

# Sign the DMG itself so Gatekeeper accepts the outer package.
codesign --force --sign "$IDENTITY" "$DMG_PATH"

echo "✓ Created $DMG_PATH"

# ── 6. Notarize & staple (only when credentials are provided) ─────────────────
if [[ -z "${NOTARIZE_APPLE_ID:-}" ]]; then
    echo ""
    echo "  Skipping notarization (set NOTARIZE_APPLE_ID / NOTARIZE_TEAM_ID / NOTARIZE_PASSWORD to enable)."
    exit 0
fi

echo "→ Submitting to Apple notary service…"
xcrun notarytool submit "$DMG_PATH" \
    --apple-id  "$NOTARIZE_APPLE_ID" \
    --password  "$NOTARIZE_PASSWORD" \
    --team-id   "$NOTARIZE_TEAM_ID" \
    --wait

echo "→ Stapling notarization ticket…"
xcrun stapler staple "$DMG_PATH"

echo "✓ Notarized and stapled: $DMG_PATH"
