# Modifiche PixelBudsBar (Minimal / Liquid Glass)

- **UI Liquid Glass (macOS 26):** sostituito `NSPopover` con `NSPanel` borderless trasparente, `.glassEffect(.regular.tint(.black.opacity(0.35)))`, layout stile Centro di Controllo con card interna arrotondata e barre batteria `Capsule()`.
- **Header e footer:** titolo completo su una riga, stato e codec su riga secondaria; rimosso il footer ridondante (tutti i comandi restano nel menu contestuale).
- **Cache batteria Custodia:** persistenza su `UserDefaults` dell'ultima percentuale valida per 6 ore (evita letture `0%` a vuoto).
- **Notifiche batteria scarica:** corretto bug in `LowBatteryNotifier.swift` aggiungendo `level > 0` per bloccare falsi avvisi allo `0%`.
- **Localizzazione italiana completa:** revisionato `it.lproj/Localizable.strings`, corretti i formati percentuali e localizzati menu contestuale (`showContextMenu()`), menu principale e titolo finestra Impostazioni.
