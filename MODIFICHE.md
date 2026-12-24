# Registro Modifiche — PixelBudsBar

Cronologia estratta dai commit Git, dalla versione base di GitHub fino all'ultima build locale.

- **2026-05-20** (`cad1903`): Add README, license, and screenshots *(base GitHub)*
- **2026-05-28** (`5456381`): Initial release: native macOS Pixel Buds Pro controller
- **2026-05-31** (`d027391`): Update build script to support debug builds and copy SPM resource bundle
- **2026-06-03** (`f34e6fb`): Update ANC mode terminology in UI and localization strings
- **2026-06-03** (`0ffd4f9`): feat: Implement reconnect functionality for Pixel Buds
- **2026-09-16** (`2f2a7cd`): fix: copy dependency SPM resource bundles into the .app
- **2026-09-16** (`bc4b708`): refactor: use a plain AppKit entry point instead of a SwiftUI App
- **2026-11-06** (`6c2cf94`): Merge upstream PR #2: fix crashing and blank settings windows (macOS 27)
- **2026-11-06** (`41da0e3`): Remove the Sparkle auto-updater; KeyboardShortcuts 3.1.0
- **2026-11-06** (`6d14104`): Menu bar battery: ignore buds that aren't reporting
- **2026-11-17** (`299d92b`): Keep last-known levels when the case lid closes
- **2026-11-17** (`44ddefe`): Menu bar: headphones icon with a battery bar per bud
- **2026-11-17** (`85fd7a4`): Menu bar: make the battery bars as tall as the headphones
- **2026-11-17** (`8c94457`): Popover: fixed battery columns with the percentage beside the bar
- **2026-11-18** (`84cdbf0`): Wait for macOS to connect the buds instead of paging them
- **2026-11-18** (`d940379`): Harden the RPC layer, drop the connect-time write, sandbox the app
- **2026-11-18** (`2d92c62`): Faster bud-in-case updates, win back docked buds, drop ring feature
- **2026-11-18** (`01349dd`): Popover: say why the case is unknown, not always "closed"
- **2026-11-18** (`0de3267`): Don't tear down on one slow reply; recover from a stuck system channel
- **2026-12-18** (`e4b84ec`): Revert "Menu bar: make the battery bars as tall as the headphones"
- **2026-12-20** (`6eb0680`): Resolve conflicts, add General low-battery toggle and Italian localization
- **2026-12-20** (`b0b0a56`): Keep settings window on active Space
- **2026-12-20** (`45e338c`): Fix popover background placement, appearance picker, and Space pinning
- **2026-12-20** (`8072524`): Improve light mode contrast and fix Space behavior for settings window
- **2026-12-20** (`5f54d99`): Update app icon
- **2026-12-20** (`7d734d9`): Liquid Glass v2
- **2026-12-21** (`15068ed`): Liquid Glass
- **2026-12-21** (`68846d3`): Tune battery thresholds, amber color, case notification, placement & BT prompt text
- **2026-12-21** (`9d9a652`): Impostazioni riorganizzate
- **2026-12-21** (`239b57f`): Nuova icona
- **2026-12-21** (`c161eca`): Bump version to 0.2.0 (2), configurable low battery threshold & placement guard
- **2026-12-21** (`ffd05f7`): Remove stale timestamp toggle, add IT translations & keep threshold picker visible
- **2026-12-21** (`667f4a3`): UI cleanup: unify General/Battery tabs, move app header to General, align IT localization with Pixel Buds app, fix Balance slider centering & BuildTimestamp
- **2026-12-21** (`124dea1`): Fix menu bar UserDefaults observer, sync low battery dot threshold & avoid .denied notification rearm loop
- **2026-12-21** (`a6bbdc7`): Popover UI: switch LiquidGlassModifier to dark translucent glass style (matching Music popup)
- **2026-12-21** (`ffcb9ca`): Popover UI: show charging bolt whenever bud is in case (even while disconnected)
- **2026-12-21** (`b821f75`): Fix Space switching on popover close in AppDelegate
- **2026-12-21** (`21ea62a`): Add popover theme picker (System/Light/Dark) with adaptive contrast
- **2026-12-21** (`40eaaa1`): Bump build to 3 (0.2.0) - 2026-12-21

## Riscrittura nativa macOS 26 / Liquid Glass
- Migrata l'interfaccia (Impostazioni e Popover) a **macOS 26** con API native **Liquid Glass** (`GlassEffectContainer` e `.glassEffect`).
- Rimossi materiali legacy (`.ultraThinMaterial` / `.regularMaterial`), `strokeBorder`, `LinearGradient` e `shadow` manuali.
- Rimosso il doppio `.glassEffect` annidato sulla pillola ANC per ripristinare il colore esatto dell'accento di sistema ed eliminare gli scatti.
- Riallineate le transizioni e le animazioni spring/bouncy su cambi di modalità, stato di connessione e banner.
