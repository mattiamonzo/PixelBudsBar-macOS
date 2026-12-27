<div align="center">

<h1>PixelBudsBar</h1>

<p><strong>A lightweight macOS menu bar app to monitor and control Google Pixel Buds, redesigned with a Liquid Glass interface.</strong></p>

<p>
  <a href="https://github.com/mattiamonzo/PixelBudsBar-macOS/releases/latest">
    <img src="https://img.shields.io/github/v/release/mattiamonzo/PixelBudsBar-macOS?style=flat-square&color=blue" alt="Release">
  </a>
  <img src="https://img.shields.io/badge/macOS-26%2B-black?style=flat-square&logo=apple" alt="macOS">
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
    <th align="center">Google Style</th>
    <th align="center">Apple Style</th>
    <th align="center">Original Style</th>
  </tr>
  <tr>
    <td align="center" valign="middle">
      <img src="docs/screenshots/popover-google.png" width="260" alt="Google Style Popover">
    </td>
    <td align="center" valign="middle">
      <img src="docs/screenshots/popover-apple.png" width="260" alt="Apple Style Popover">
    </td>
    <td align="center" valign="middle">
      <img src="docs/screenshots/popover-original.png" width="260" alt="Original Style Popover">
    </td>
  </tr>
</table>

<p align="center">
  <img src="docs/screenshots/settings.png" width="520" alt="Settings"><br>
  <sub><strong>Settings</strong> — Unified layout with Sparkle Updates, Original / Apple / Google style switcher, theme picker, menu bar options, shortcuts, and diagnostics</sub>
</p>

<p align="center">
  <img src="docs/screenshots/notification.png" width="320" alt="Low-Battery Notification">
</p>

---

## What's New in This Fork

> Maintained fork of `alexwitter/PixelBudsMacOS` focused on macOS polish, **Liquid Glass** aesthetics, dynamic UI sizing and icons, reliable low-battery indicators, and full 6-language localization.

| Area | Highlights |
| :--- | :--- |
| **Interface & Design** | Native macOS 26 **Liquid Glass** popover and Settings, system accent color, theme picker (**System / Light / Dark**). |
| **Dynamic UI** | Dynamic popover width, **Apple / Google naming style**, disconnect timer and charging indicators. |
| **Quick Controls** | Mask-knockout **Conversation Detection** toggle directly inside the popover. |
| **Menu Bar** | Icon only or **ANC mode dot**, optional battery percentage (with case fallback). Low battery is signalled by a notification. |
| **Battery & Reliability** | Reads live notification thresholds directly from `UserDefaults`, refreshes the menu bar instantly on changes, avoids `.denied` notification loops, and fixes macOS Space switching on popover close. |
| **Settings Redesign** | Fixed sidebar, one page per section, uniform controls. |
| **Localization** | **6 languages:** English (`en`), Italian (`it`, aligned with the official Pixel Buds app), German (`de`), Spanish (`es`), French (`fr`), and Japanese (`ja`). |
| **Tooling & Diagnostics** | Improved clipboard copy and `OSLogStore` logging, reduced RPC log noise, `Scripts/install.sh` with rollback support, `check-app.py`, and automatic build numbering. |

---

## Compatibility

| Earbuds | Status |
|---|---|
| Pixel Buds Pro 2 | ✅ Tested |
| Pixel Buds Pro | ⚠️ Should work (no Adaptive mode), not tested |
| Pixel Buds 2a | ⚠️ May work (no Adaptive mode in this app), not tested |
| Pixel Buds A-Series, 2nd gen and older | ❌ Not supported |
| Other brands | ❌ Not supported |

- Requires **macOS 26 or later**. The prebuilt DMG is for **Apple Silicon**; Intel Macs are untested.
- Pair the earbuds in macOS Bluetooth settings first.
- Other apps talking to the buds (e.g. the Pixel Buds web app) may block the connection.

> **Disclaimer:** unofficial project, not affiliated with or endorsed by Google or Apple. It relies on the reverse-engineered Maestro protocol, so a firmware update may break features at any time. Provided as is, without warranty.

## Install

### Option 1 — Prebuilt `.dmg` (Recommended)

1. Download **`PixelBudsBar-macOS.dmg`** from the [Releases page](https://github.com/mattiamonzo/PixelBudsBar-macOS/releases/latest).
2. Open the `.dmg` and drag **`PixelBudsBar.app`** into **Applications**.
3. The app is ad-hoc signed: if macOS blocks the first launch, go to **System Settings → Privacy & Security → Open Anyway**, or run:

       xattr -cr /Applications/PixelBudsBar.app

### Option 3 — Build from Source

**Requirements:** macOS 26 or later (the DMG is for Apple Silicon), Xcode 26 / Command Line Tools 26.

    git clone https://github.com/mattiamonzo/PixelBudsBar-macOS.git
    cd PixelBudsBar-macOS
    ./Scripts/install.sh

The script checks the project, builds the release binary, signs it ad-hoc for local use, and launches `PixelBudsBar.app`.

---

## Usage

1. **Left-click** the menu bar icon to open battery levels, ANC controls, and the quick **Conversation Detection** toggle.
2. **Right-click** the icon for quick access to **Reconnect**, **Settings**, and **Quit**.
3. Open **Settings → General / Menu bar** to customize theme, Apple/Google naming style, shortcuts, icon mode, and battery percentage.

## License

Same license as the upstream repository (`alexwitter/PixelBudsMacOS`). See `LICENSE` for details.