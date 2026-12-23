<div align="center">

<h1>PixelBudsBar</h1>

<p><strong>A lightweight macOS menu bar app to monitor and control Google Pixel Buds, redesigned with a Liquid Glass interface.</strong></p>

<p>
  <a href="https://github.com/mattiamonzo/PixelBudsBar-macOS/releases/latest">
    <img src="https://img.shields.io/github/v/release/mattiamonzo/PixelBudsBar-macOS?style=flat-square&color=blue" alt="Release">
  </a>
  <img src="https://img.shields.io/badge/macOS-14%2B-black?style=flat-square&logo=apple" alt="macOS">
  <img src="https://img.shields.io/badge/Swift-Menu%20Bar%20App-orange?style=flat-square&logo=swift" alt="Swift">
  <img src="https://img.shields.io/badge/Languages-6-brightgreen?style=flat-square" alt="Languages">
</p>

<p>
  <a href="https://github.com/mattiamonzo/PixelBudsBar-macOS/releases/latest"><strong>⬇️ Download Latest Release (.dmg)</strong></a>
  &nbsp;·&nbsp;
  <a href="#whats-new-in-this-fork">What's New</a>
  &nbsp;·&nbsp;
  <a href="#build-from-source">Build from Source</a>
</p>

</div>

---

## Screenshots

<table align="center">
  <tr>
    <th align="center">Connected</th>
    <th align="center">Disconnected</th>
  </tr>
  <tr>
    <td align="center" valign="middle">
      <img src="docs/screenshots/popover-connected.png" width="380" alt="Connected Popover">
    </td>
    <td align="center" valign="middle">
      <img src="docs/screenshots/popover-disconnected.png" width="380" alt="Disconnected Popover">
    </td>
  </tr>
</table>

<p align="center">
  <img src="docs/screenshots/settings.png" width="520" alt="Settings"><br>
  <sub><strong>Settings</strong> — Unified layout with theme picker, menu bar options, shortcuts, and diagnostics</sub>
</p>

<table align="center">
  <tr>
    <th align="center">Low-Battery Notification</th>
    <th align="center">Menu Bar Low-Battery Indicator</th>
  </tr>
  <tr>
    <td align="center" valign="middle">
      <img src="docs/screenshots/notification.png" width="320" alt="Low-Battery Notification">
    </td>
    <td align="center" valign="middle">
      <img src="docs/screenshots/menubar-low-battery.png" width="200" alt="Menu Bar Low-Battery Indicator">
    </td>
  </tr>
</table>

---

## What's New in This Fork

> Maintained fork of `alexwitter/PixelBudsMacOS` focused on macOS polish, **Liquid Glass** aesthetics, dynamic UI sizing and icons, reliable low-battery indicators, and full 6-language localization.

| Area | Highlights |
| :--- | :--- |
| **Interface & Design** | Translucent **Liquid Glass** popover (`LiquidGlassModifier`) with automatic light/dark menu bar adaptation (`NSColor.labelColor`). App-wide theme picker (**System / Light / Dark**) with adaptive contrast. |
| **Dynamic UI** | Dynamic popover width to avoid truncation across languages, smooth animations, segmented pickers, fade transition for **Apple / Google naming style**, live disconnect timer (*"Not connected for more than 4 h"* without a background `TimelineView`), and charging bolt shown even while disconnected. |
| **Quick Controls** | Mask-knockout **Conversation Detection** toggle directly inside the popover. |
| **Menu Bar** | Choose between **icon-only (monochrome)** or **ANC mode indicator dot**, optional battery percentage (with case fallback), and selectable low-battery alert style (**Icon + battery** badge or **Red icon**). |
| **Battery & Reliability** | Reads live notification thresholds directly from `UserDefaults`, refreshes the menu bar instantly on changes, detects low case battery even when `caseChargingKnown` is unset, avoids `.denied` notification loops, and fixes macOS Space switching on popover close. |
| **Settings Redesign** | Unified General/Battery layout, page headers, **Shortcuts** in General, unified Balance footer, and manual restart banner where needed. |
| **Localization** | **6 languages:** English (`en`), Italian (`it`, aligned with the official Pixel Buds app), German (`de`), Spanish (`es`), French (`fr`), and Japanese (`ja`). |
| **Tooling & Diagnostics** | Improved clipboard copy and `OSLogStore` logging, reduced RPC log noise, `Scripts/install.sh` with rollback support, `check-app.py`, and automatic build numbering. |

---

## Install

### Option 1 — Prebuilt `.dmg` (Recommended)

1. Download **`PixelBudsBar-macOS.dmg`** from the [Releases page](https://github.com/mattiamonzo/PixelBudsBar-macOS/releases/latest).
2. Open the `.dmg` and drag **`PixelBudsBar.app`** into **Applications**.
3. The app is ad-hoc signed: if macOS blocks the first launch, go to **System Settings → Privacy & Security → Open Anyway**, or run:

       xattr -cr /Applications/PixelBudsBar.app

### Option 2 — Build from Source

**Requirements:** macOS 14 or later, Xcode / Swift toolchain.

    git clone https://github.com/mattiamonzo/PixelBudsBar-macOS.git
    cd PixelBudsBar-macOS
    ./Scripts/install.sh

The script checks the project, builds the release binary, signs it ad-hoc for local use, and launches `PixelBudsBar.app`.

---

## Usage

1. **Left-click** the menu bar icon to open battery levels, ANC controls, and the quick **Conversation Detection** toggle.
2. **Right-click** the icon for quick access to **Reconnect**, **Settings**, and **Quit**.
3. Open **Settings → General / Menu bar** to customize theme, Apple/Google naming style, shortcuts, icon mode, battery percentage, and low-battery indicator style.

## License

Same license as the upstream repository (`alexwitter/PixelBudsMacOS`). See `LICENSE` for details.