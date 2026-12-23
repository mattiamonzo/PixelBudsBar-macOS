# PixelBudsBar

A lightweight macOS menu bar app to monitor and control Google Pixel Buds, redesigned with a **Liquid Glass** interface.

> **Fork note:** This is a maintained fork of `alexwitter/PixelBudsMacOS` focused on macOS polish, Liquid Glass aesthetics, dynamic UI sizing and icons, reliable low-battery indicators, and full 6-language localization.

## Screenshots

| Connected | Disconnected |
| :---: | :---: |
| ![Connected Popover](docs/screenshots/popover-connected.png) | ![Disconnected Popover](docs/screenshots/popover-disconnected.png) |

| Settings | Low-Battery Notification |
| :---: | :---: |
| ![Settings](docs/screenshots/settings.png) | ![Notification](docs/screenshots/notification.png) |

| Menu Bar Low-Battery Indicator |
| :---: |
| ![Menu bar low battery](docs/screenshots/menubar-low-battery.png) |

## What's New in This Fork

### Interface & Design
- **Liquid Glass UI:** translucent glass popover (`LiquidGlassModifier`) with automatic light/dark menu bar adaptation (`NSColor.labelColor`).
- **App-wide theme picker:** choose between **System**, **Light**, and **Dark** with adaptive contrast and live sync across popover and settings.
- **Dynamic interface (sizing, icons & animations):**
  - Dynamic popover width to prevent truncation across languages.
  - Smooth UI animations, segmented pickers, and a **fade transition** for the **Apple / Google naming style** toggle.
  - Live disconnect timer that switches to *"Not connected for more than 4 h"* after 4 hours without a background `TimelineView`.
  - Charging bolt shown whenever an earbud is in the case, even while disconnected.
- **Quick Conversation Detection toggle:** mask-knockout button right inside the popover for fast access.

### Menu Bar Customization
- **Selectable icon mode:** icon-only (monochrome) or with a colored **ANC mode indicator dot**.
- **Optional battery percentage:** shows the lowest bud level in the menu bar, with optional case inclusion and fallback.
- **Selectable low-battery indicator:** choose between **Icon + battery** (side `battery.25percent` badge) and **Red icon** directly in Settings → Menu bar.

### Battery, Reliability & Fixes
- **Reliable low-battery alerts:** reads the live notification threshold directly from `UserDefaults`, refreshes the menu bar instantly on preference changes, reports low case battery even when `caseChargingKnown` is unset, and avoids `.denied` notification re-arm loops.
- **Fixed macOS Space switching** when closing the popover.
- **Redesigned Settings:** unified General/Battery layout, page headers, **Shortcuts** moved to General, unified Balance footer, and manual restart banner where needed.

### Localization
- **Localized in 6 languages:** English (`en`), Italian (`it`, aligned with the official Pixel Buds app), German (`de`), Spanish (`es`), French (`fr`), and Japanese (`ja`), with unified keys and standardized low-battery notification copy.

### Diagnostics & Tooling
- Improved diagnostics clipboard copy and `OSLogStore` logging.
- Reduced RPC log noise and resolved SwiftUI view-update/layout warnings.
- `Scripts/install.sh` with rollback support, `check-app.py`, automatic build numbering, and release script.

## Requirements

- macOS 13 or later
- Xcode / Swift toolchain (to build from source)

## Build & Install

    git clone https://github.com/mattiamonzo/PixelBudsBar-macOS.git
    cd PixelBudsBar-macOS
    ./Scripts/install.sh

The script checks the project, builds the release binary, signs it ad-hoc for local use, and launches `PixelBudsBar.app`.

## Usage

1. Click the menu bar icon to open battery levels, ANC controls, and the quick Conversation Detection toggle.
2. Right-click the icon for quick access to **Reconnect**, **Settings**, and **Quit**.
3. Open **Settings → General / Menu bar** to customize theme, Apple/Google naming style, shortcuts, icon-only vs. ANC dot mode, battery percentage, and low-battery indicator style.

## License

Same license as the upstream repository (`alexwitter/PixelBudsMacOS`). See `LICENSE` for details.