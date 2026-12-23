import AppKit
import QuartzCore
import Combine
import IOBluetooth
import MaestroIOBluetooth
import OSLog
import SwiftUI

private let log = Logger(subsystem: "com.kshmlg.PixelBudsBar", category: "bt-watch")

extension Notification.Name {
    /// Posted by the popover (or anywhere else in the UI) to ask the
    /// AppDelegate to open the settings window. Using a notification keeps
    /// SwiftUI views decoupled from the concrete delegate type.
    static let openPixelBudsSettings = Notification.Name("openPixelBudsSettings")
}

/// Owns the menu-bar UI: NSStatusItem with our custom icon + battery %,
/// plus an NSPopover that hosts BudsPopoverView. The model state is observed
/// via Combine so the status item label tracks @Published changes.
///
/// We use NSStatusItem instead of SwiftUI's MenuBarExtra because MenuBarExtra
/// doesn't expose programmatic control over its popover — we need that to
/// auto-open on first launch so the user discovers the icon.
private final class KeyablePanel: NSPanel {
    override var canBecomeKey: Bool { true }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    static let popoverThemeKey = "pixelBudsBar.popoverTheme"
    let model = BudsViewModel()
    let loginItem = LoginItemManager()
    let lowBatteryNotifier = LowBatteryNotifier()

private var statusItem: NSStatusItem!
    private var panel: NSPanel?
    private var contextPanel: NSPanel?
    private var clickOutsideMonitor: Any?
    private var lastCloseTime: Date = .distantPast
    private var isAdjustingPanelFrame = false
    private var cancellables: Set<AnyCancellable> = []

    /// Retains the IOBluetooth baseband-connect subscription. When the buds
    /// re-establish their ACL link (e.g. multipoint focus handed back from the
    /// phone), this fires and we rebuild the Maestro session immediately
    /// instead of waiting on the blind backoff loop in BudsViewModel.
    private var budsConnectNotification: IOBluetoothUserNotification?

    /// Settings window is created lazily on first open and reused afterwards.
    private var settingsWindow: NSWindow?
    /// True while the settings window has acquired the model's connection.
    /// Prevents double-acquire on re-open and double-release on close.
    private var settingsHoldsConnection = false

    /// Toggleable from Settings → Application. When true (the default) we
    /// pop the popover every time the app launches, so the latest battery
    /// and connection state are visible without clicking. False starts the
    /// app silent — the icon is there, but nothing pops.
    static let autoOpenOnLaunchKey = "pixelBudsBar.autoOpenOnLaunch"
    static let lowBatteryIconStyleKey = "pixelBudsBar.lowBatteryIconStyle"

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        configureStatusItem()
        configurePopover()
        observeModel()
        Hotkeys.register(model: model)
        NotificationCenter.default.publisher(for: UserDefaults.didChangeNotification)
            .map { _ in
                [
                    UserDefaults.standard.bool(forKey: "pixelBudsBar.showPercentInMenuBar") ? 1 : 0,
                    UserDefaults.standard.bool(forKey: "pixelBudsBar.showCaseInMenuBar") ? 1 : 0,
                    UserDefaults.standard.bool(forKey: "monochromeStyle") ? 1 : 0,
                    UserDefaults.standard.integer(forKey: LowBatteryNotifier.thresholdKey),
                    (["none": 0, "sideBattery": 1, "tintRed": 2][UserDefaults.standard.string(forKey: Self.lowBatteryIconStyleKey) ?? "sideBattery"] ?? 1)
                ]
            }
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.refreshStatusItem() }
            .store(in: &cancellables)

        // If the user has background monitoring enabled (default ON) acquire
        // a long-lived connection slot now so battery alerts work without
        // requiring the popover to be open.
        model.bootstrapBackgroundMonitoring()
observeBluetoothReconnects()

        NotificationCenter.default.addObserver(
            forName: .openPixelBudsSettings,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            // `queue: .main` guarantees we're on the main queue at runtime,
            // but the closure type itself is nonisolated. Assume isolation
            // so the call into our @MainActor method type-checks without an
            // extra Task hop.
            MainActor.assumeIsolated {
                self?.openSettings()
            }
        }

        if UserDefaults.standard.bool(forKey: "pixelBudsBar.reopenSettings") {
            UserDefaults.standard.removeObject(forKey: "pixelBudsBar.reopenSettings")
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) { [weak self] in
                self?.openSettings()
            }
        }

        NotificationCenter.default.addObserver(forName: NSApplication.didResignActiveNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.closePanel()
                self?.closeContextPanel()
            }
        }
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.closePanel()
                self?.closeContextPanel()
            }
        }
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.model.clearSnapshotIfExpired()
            }
        }

        // Launch UX: pop the popover so battery / connection state are
        // immediately visible. Two subtleties make this trickier than a
        // straight `showPopover()`:
        //  * AppKit needs a beat to lay out the status item, otherwise
        //    `popover.show(relativeTo:of:)` anchors to a button whose
        //    window isn't on screen yet and nothing renders.
        //  * Accessory apps start inactive, so a .transient popover
        //    dismisses itself the same run-loop tick it opens. Calling
        //    `NSApp.activate(...)` first makes it stick until the user
        //    clicks somewhere else.
        let defaults = UserDefaults.standard
        let autoOpenAllowed = defaults.object(forKey: Self.autoOpenOnLaunchKey) as? Bool ?? true
        if autoOpenAllowed {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
                guard let self else { return }
                self.showPopover()
            }
        }
    }

    // MARK: - Setup

    private func configureStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.button?.appearance = nil
        guard let button = statusItem.button else { return }
        button.action = #selector(handleStatusItemClick(_:))
        button.target = self
        // Left = popover, right = NSMenu. We intentionally don't set
        // `statusItem.menu` directly because that hijacks the left-click too;
        // dispatching on both events and branching on `currentEvent.type`
        // keeps left-click behavior unchanged.
        button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        refreshStatusItem()
    }

    


    
    /// Aspetto dei pannelli sincronizzato con la preferenza dell'utente.
    private func panelAppearance() -> NSAppearance? {
        switch UserDefaults.standard.string(forKey: Self.popoverThemeKey) ?? "system" {
        case "light":
            return NSAppearance(named: .aqua)
        case "dark":
            return NSAppearance(named: .darkAqua)
        default:
            return nil
        }
    }

    private func applyPanelTheme() {
        let appearance = panelAppearance()
        panel?.appearance = appearance
        contextPanel?.appearance = appearance
    }

    private func settingsAppearance() -> NSAppearance? {
        NSAppearance(named: .aqua)
    }

    private func pinWindowToCurrentSpace(_ window: NSWindow?, center: Bool = false) {
        guard let window else { return }
        if window === settingsWindow || window.styleMask.contains(.titled) {
            window.collectionBehavior = [.moveToActiveSpace, .fullScreenNone]
        } else {
            window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        }
        if center {
            if let screen = NSScreen.main ?? NSScreen.screens.first {
                let frame = screen.visibleFrame
                window.setFrameOrigin(NSPoint(
                    x: frame.midX - window.frame.width / 2,
                    y: frame.midY - window.frame.height / 2))
            } else {
                window.center()
            }
        }
    }

    private func configurePopover() {
        let hosting = NSHostingController(rootView: BudsPopoverView(model: model))
        hosting.sizingOptions = .preferredContentSize

        let p = KeyablePanel(
            contentRect: NSRect(x: 0, y: 0, width: 280, height: 200),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        p.isOpaque = false
        p.backgroundColor = .clear
        p.appearance = panelAppearance()
        p.hasShadow = false
        pinWindowToCurrentSpace(p, center: false)
        p.level = .popUpMenu
        p.delegate = self
        p.contentViewController = hosting
        hosting.view.wantsLayer = true
        hosting.view.layer?.backgroundColor = NSColor.clear.cgColor
        hosting.view.layer?.cornerRadius = 22
        hosting.view.layer?.masksToBounds = true
        panel = p
    }

    private func observeModel() {
        Publishers
            .CombineLatest3(model.$snapshot, model.$connectionState, model.$showsLiveData)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _, _, _ in self?.refreshStatusItem() }
            .store(in: &cancellables)

        NotificationCenter.default.publisher(for: UserDefaults.didChangeNotification)
            .map { _ in UserDefaults.standard.string(forKey: Self.popoverThemeKey) ?? "system" }
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.applyPanelTheme() }
            .store(in: &cancellables)

        // Funnel each new snapshot into the low-battery notifier. Distinct
        // values only, so a noisy stream of identical snapshots doesn't
        // matter — the notifier already has hysteresis but skipping the
        // re-evaluation entirely is cheaper.
        model.$snapshot
            .compactMap { $0 }
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] snap in
                guard let self else { return }
lowBatteryNotifier.process(snapshot: snap, isLive: self.model.showsLiveData)
                if snap.caseChargingKnown && snap.caseBattery > 0 {
                    UserDefaults.standard.set(Int(snap.caseBattery), forKey: "lastKnownCaseBattery")
                    UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: "lastKnownCaseTime")
                }
            }
            .store(in: &cancellables)
    }

    /// Subscribe to system-wide Bluetooth baseband connect events. IOBluetooth
    /// delivers these on the registering thread's run loop — we register from
    /// the main run loop here, so `budsBasebandConnected` is invoked on main.
    private func observeBluetoothReconnects() {
        budsConnectNotification = IOBluetoothDevice.register(
            forConnectNotifications: self,
            selector: #selector(budsBasebandConnected(_:device:))
        )
    }

    /// Fires whenever *any* Bluetooth device establishes a baseband connection.
    /// We filter to our Pixel Buds and, when we're not already healthy, force a
    /// fresh Maestro session. A baseband (re)connect after a multipoint handoff
    /// almost always means our RFCOMM control channel went stale, so this is the
    /// moment to rebuild it — and it un-wedges the case where the backoff loop
    /// has been failing to re-acquire the channel while the phone held primary.
    @objc private func budsBasebandConnected(
        _ notification: IOBluetoothUserNotification,
        device: IOBluetoothDevice
    ) {
        let cod = UInt32(device.classOfDevice)
        let isBuds = (device.name ?? "").lowercased().contains("pixel buds")
            && (cod == 0x240404 || cod == 0x244404)
        guard isBuds else { return }
        // Only intervene when we're idle or wedged in an error. We must NOT
        // interrupt an in-progress connect (`.connecting`) — that includes the
        // very first connect at launch, which races this notification — nor a
        // healthy `.connected` session (its own stream-drop handling covers
        // blips). Forcing a reconnect mid-open would cancel the in-flight open
        // and churn for nothing.
        switch model.connectionState {
        case .connecting, .connected:
            return
        case .idle, .notConnected, .error:
            log.info("buds baseband connected while \(String(describing: self.model.connectionState)) — forcing Maestro reconnect")
            model.forceReconnect()
        }
    }

    // MARK: - Status item rendering

    private func refreshStatusItem() {
        guard let button = statusItem?.button else { return }
        if case .error = model.connectionState {
            button.image = NSImage(systemSymbolName: "exclamationmark.circle",
                                   accessibilityDescription: "Pixel Buds — error")
            button.title = ""
        } else {
            // ANC badge: only show a colored dot when ANC is actively doing
            // something. For Off/Unknown we keep the plain template so the
            // icon still inverts on click and follows label color naturally.
            let ancBadge = (model.showsLiveData && !UserDefaults.standard.bool(forKey: "monochromeStyle")) ? Self.ancBadgeColor(for: model.snapshot?.anc) : nil
            let rawThreshold = UserDefaults.standard.integer(forKey: LowBatteryNotifier.thresholdKey)
            let effectiveThreshold = Int32(rawThreshold > 0 ? rawThreshold : lowBatteryNotifier.threshold)
            let lowBattery = model.showsLiveData && Self.hasLowBattery(snapshot: model.snapshot, threshold: effectiveThreshold)
            button.image = Self.budsIcon(ancBadge: ancBadge, lowBattery: lowBattery, connected: model.showsLiveData || (panel?.isVisible == true))
            button.title = Self.menuBarPercentTitle(snapshot: model.snapshot, live: model.showsLiveData)
        }
    }

    private static func menuBarPercentTitle(snapshot: BudsViewModel.BudsSnapshot?, live: Bool) -> String {
        guard UserDefaults.standard.bool(forKey: "pixelBudsBar.showPercentInMenuBar"),
              live, let s = snapshot else { return "" }
        var values: [Int32] = []
        if !s.leftStale && s.leftBattery > 0 { values.append(s.leftBattery) }
        if !s.rightStale && s.rightBattery > 0 { values.append(s.rightBattery) }
        if UserDefaults.standard.bool(forKey: "pixelBudsBar.showCaseInMenuBar") {
            if !s.caseStale && s.caseBattery > 0 {
                values.append(s.caseBattery)
            } else {
                let cachedCase = UserDefaults.standard.integer(forKey: "lastKnownCaseBattery")
                if cachedCase > 0 {
                    values.append(Int32(cachedCase))
                }
            }
        }
        guard let low = values.min() else { return "" }
        return " \(low)%"
    }

    private static func ancBadgeColor(for state: MaestroPw_AncState?) -> NSColor? {
        switch state {
        case .active:   return .systemBlue
        case .aware:    return .systemGreen
        case .adaptive: return .systemPurple
        default:        return nil
        }
    }

    /// True when any non-charging source (left, right, case) is at or below
    /// the same threshold the notifier uses (15%). We deliberately skip a bud
    /// that's actively charging — same reasoning as LowBatteryNotifier: the
    /// user just docked it, surfacing a "low" indicator is noise. A stale bud
    /// is asleep in a closed case, which is charging it, so it's skipped too.
    private static func hasLowBattery(snapshot: BudsViewModel.BudsSnapshot?, threshold: Int32 = 15) -> Bool {
        guard let s = snapshot else { return false }
        if !s.leftCharging && !s.leftStale && s.leftBattery > 0 && s.leftBattery <= threshold { return true }
        if !s.rightCharging && !s.rightStale && s.rightBattery > 0 && s.rightBattery <= threshold { return true }
        if !s.caseCharging && s.caseBattery > 0 && s.caseBattery <= threshold {
            return true
        }
        return false
    }

    // MARK: - Popover lifecycle

    @objc private func handleStatusItemClick(_ sender: Any?) {
        // `currentEvent` is set by AppKit to the event that fired the action,
        // so we can tell apart left vs. right click without subclassing the
        // status bar button.
        if NSApp.currentEvent?.type == .rightMouseUp {
            showContextMenu()
            return
        }
        if contextPanel?.isVisible == true {
            closeContextPanel()
            return
        }
        if panel?.isVisible == true {
            closePanel()
        } else if Date().timeIntervalSince(lastCloseTime) > 0.25 {
            showPopover()
        }
    }

    private func showPopover() {
        guard let button = statusItem?.button,
              button.window != nil,
              let p = panel else { return }

        p.appearance = panelAppearance()
        if let vc = p.contentViewController {
            vc.view.layoutSubtreeIfNeeded()
            let size = vc.view.fittingSize
            if size.width > 0, size.height > 0 {
                p.setContentSize(size)
            }
        }

        repositionPanel(animated: false)
        p.makeKeyAndOrderFront(nil)
        repositionPanel(animated: false)
        refreshStatusItem()

        NotificationCenter.default.removeObserver(self, name: NSWindow.didResizeNotification, object: p)
        NotificationCenter.default.addObserver(
            forName: NSWindow.didResizeNotification,
            object: p,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.repositionPanel(animated: false)
            }
        }

        if let m = clickOutsideMonitor {
            NSEvent.removeMonitor(m)
        }
        clickOutsideMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            self?.closePanel()
        }
    }

    private func repositionPanel(animated: Bool = false) {
        guard let button = statusItem?.button,
              let btnWindow = button.window,
              let p = panel else { return }

        let rectOnScreen = btnWindow.convertToScreen(button.convert(button.bounds, to: nil))
        var x = rectOnScreen.midX - p.frame.width / 2
        var y = rectOnScreen.minY - p.frame.height
        if let screen = btnWindow.screen ?? NSScreen.main {
            let vf = screen.visibleFrame
            let margin: CGFloat = 8
            x = max(vf.minX + margin, min(x, vf.maxX - p.frame.width - margin))
            y = max(vf.minY + margin, min(y, vf.maxY - p.frame.height))
        }
        guard !isAdjustingPanelFrame else { return }
        let target = NSPoint(x: x, y: y)
        guard p.frame.origin != target else { return }
        isAdjustingPanelFrame = true
        defer { isAdjustingPanelFrame = false }

        _ = animated
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.allowsImplicitAnimation = false
            p.setFrameOrigin(target)
        }
    }

    private func closePanel() {
        guard panel?.isVisible == true else { return }
        lastCloseTime = Date()
        if let p = panel {
            NotificationCenter.default.removeObserver(self, name: NSWindow.didResizeNotification, object: p)
        }
        panel?.orderOut(nil)
        refreshStatusItem()
        if NSApp.activationPolicy() == .accessory {
            NSApp.hide(nil)
        }
        if let m = clickOutsideMonitor {
            NSEvent.removeMonitor(m)
            clickOutsideMonitor = nil
        }
    }

    func windowDidResignKey(_ notification: Notification) {
        // Un clic sulla finestra Impostazioni lascia il popover aperto.
        if let sw = settingsWindow, NSApp.currentEvent?.window === sw { return }
        if let win = notification.object as? NSPanel {
            if win === panel { closePanel() }
            if win === contextPanel { closeContextPanel() }
        }
    }

    /// Builds the app's main menu bar. The SwiftUI `App` wrapper used to
    /// supply this implicitly; with a plain AppKit entry point we own it.
    /// Without it ⌘Q and ⌘W stop working while the settings window is open —
    /// an accessory app shows no menu bar until `openSettings()` flips the
    /// activation policy to `.regular`.
    func makeMainMenu() -> NSMenu {
        let appName = Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String
            ?? ProcessInfo.processInfo.processName

        let mainMenu = NSMenu()

        // App menu. AppKit names it from the first item's submenu, so the
        // submenu carries the title rather than the top-level item.
        let appMenu = NSMenu(title: appName)

        let settingsItem = NSMenuItem(
            title: String(localized: "Settings…"),
            action: #selector(menuOpenSettings),
            keyEquivalent: ","
        )
        settingsItem.target = self
        appMenu.addItem(settingsItem)

        appMenu.addItem(.separator())

        appMenu.addItem(NSMenuItem(
            title: String(format: String(localized: "Hide %@"), appName),
            action: #selector(NSApplication.hide(_:)),
            keyEquivalent: "h"
        ))

        appMenu.addItem(.separator())

        let quitItem = NSMenuItem(
            title: String(format: String(localized: "Quit %@"), appName),
            action: #selector(menuQuit),
            keyEquivalent: "q"
        )
        quitItem.target = self
        appMenu.addItem(quitItem)

        let appMenuItem = NSMenuItem()
        appMenuItem.submenu = appMenu
        mainMenu.addItem(appMenuItem)

        // Window menu — this is what gives the settings window ⌘W. The items
        // are nil-targeted so AppKit routes them to the key window.
        let windowMenu = NSMenu(title: String(localized: "Window"))
        windowMenu.addItem(NSMenuItem(
            title: String(localized: "Close"),
            action: #selector(NSWindow.performClose(_:)),
            keyEquivalent: "w"
        ))
        windowMenu.addItem(NSMenuItem(
            title: String(localized: "Minimize"),
            action: #selector(NSWindow.performMiniaturize(_:)),
            keyEquivalent: "m"
        ))

        let windowMenuItem = NSMenuItem()
        windowMenuItem.submenu = windowMenu
        mainMenu.addItem(windowMenuItem)
        NSApp.windowsMenu = windowMenu

        return mainMenu
    }

    /// Builds and displays the right-click NSMenu next to the status item.
    /// Built fresh each time it's shown.
    private func showContextMenu() {
        guard let button = statusItem?.button, button.window != nil else { return }
        closePanel()

        if contextPanel == nil {
            let view = GlassContextMenuView(
                onReconnect: { [weak self] in
                    self?.closeContextPanel()
                    self?.menuReconnect()
                },
                onSettings: { [weak self] in
                    self?.closeContextPanel()
                    self?.menuOpenSettings()
                },
                onQuit: { [weak self] in
                    self?.closeContextPanel()
                    self?.menuQuit()
                }
            )
            let hosting = NSHostingController(rootView: view)
            hosting.sizingOptions = .preferredContentSize

            let p = KeyablePanel(
                contentRect: NSRect(x: 0, y: 0, width: 220, height: 120),
                styleMask: [.borderless, .nonactivatingPanel],
                backing: .buffered,
                defer: false
            )
            p.isOpaque = false
            p.backgroundColor = .clear
        p.appearance = panelAppearance()
            p.hasShadow = false
        pinWindowToCurrentSpace(p, center: false)
            p.level = .popUpMenu
            p.delegate = self
            p.contentViewController = hosting
            hosting.view.wantsLayer = true
            hosting.view.layer?.backgroundColor = NSColor.clear.cgColor
            hosting.view.layer?.cornerRadius = 18
            hosting.view.layer?.masksToBounds = true
            contextPanel = p
        }

        guard let p = contextPanel else { return }
        p.appearance = panelAppearance()
        if let vc = p.contentViewController {
            vc.view.layoutSubtreeIfNeeded()
        }
        p.contentView?.layoutSubtreeIfNeeded()

        func applyContextFrame() {
            guard let btn = statusItem?.button, let bw = btn.window else { return }
            let fitting = p.contentViewController?.view.fittingSize ?? p.contentView?.fittingSize ?? p.frame.size
            let w = round(fitting.width > 1 ? fitting.width : p.frame.width)
            let h = round(fitting.height > 1 ? fitting.height : p.frame.height)

            let rectOnScreen = bw.convertToScreen(btn.convert(btn.bounds, to: nil))
            let gap: CGFloat = 0
            var x = round(rectOnScreen.midX - w / 2)
            var y = round(rectOnScreen.minY - h - gap)

            if let screen = bw.screen ?? NSScreen.main {
                let vf = screen.visibleFrame
                let margin: CGFloat = 8
                x = max(vf.minX + margin, min(x, vf.maxX - w - margin))
                y = min(y, vf.maxY - h)
                y = max(vf.minY + margin, y)
            }

            CATransaction.begin()
            CATransaction.setDisableActions(true)
            p.setFrame(NSRect(x: x, y: y, width: w, height: h), display: true, animate: false)
            CATransaction.commit()
        }

        applyContextFrame()
        p.makeKeyAndOrderFront(nil)
        DispatchQueue.main.async { [weak p] in
            guard let p, p.isVisible else { return }
            applyContextFrame()
        }

        if let m = clickOutsideMonitor {
            NSEvent.removeMonitor(m)
        }
        clickOutsideMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            self?.closePanel()
            self?.closeContextPanel()
        }
    }

    private func closeContextPanel() {
        guard contextPanel?.isVisible == true else { return }
        lastCloseTime = Date()
        contextPanel?.orderOut(nil)
        if let m = clickOutsideMonitor {
            NSEvent.removeMonitor(m)
            clickOutsideMonitor = nil
        }
    }

    @objc private func menuReconnect() {
        model.forceReconnect()
    }

    @objc private func menuOpenSettings() {
        openSettings()
    }

    @objc private func menuQuit() {
        NSApp.terminate(nil)
    }

    // MARK: - Settings window

    /// Open (or refocus) the settings window. Holds a connection ticket while
    /// the window is visible so the popover closing afterwards doesn't churn
    /// the RFCOMM channel.
    func openSettings() {
        if settingsWindow == nil {
            let controller = NSHostingController(
                rootView: SettingsView(model: model, loginItem: loginItem, notifier: lowBatteryNotifier)
            )
            controller.sizingOptions = []

            // Build the window explicitly so size + style mask are guaranteed,
            // rather than relying on NSWindow(contentViewController:) defaults.
            // The sidebar layout asks for ~720×780 via its idealWidth/idealHeight;
            // matching the initial rect avoids a visible reflow on first open.
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 740, height: 780),
                styleMask: [.titled, .closable],
                backing: .buffered,
                defer: false
            )
            window.contentViewController = controller
            window.setContentSize(NSSize(width: 740, height: 780))
            window.title = String(localized: "Pixel Buds Settings")
            window.isReleasedWhenClosed = false
            window.appearance = settingsAppearance()
            pinWindowToCurrentSpace(window, center: true)
            window.delegate = self
            window.center()
            settingsWindow = window
        }
        // Acquire BEFORE popover closes so we don't drop count to 0 in the
        // middle of switching surfaces.
        if !settingsHoldsConnection {
            model.acquireConnection()
            settingsHoldsConnection = true
        }
        closePanel()
        closeContextPanel()
        // Accessory apps don't bring windows to front via .activate alone;
        // temporarily switch to .regular so the OS treats the settings window
        // as a real app window. We flip back to .accessory on close.
        if let win = settingsWindow {
            win.collectionBehavior = [.moveToActiveSpace, .fullScreenNone]
            if let vc = win.contentViewController {
                let fitting = vc.view.fittingSize
                if fitting.width > 0 && fitting.height > 0 {
                    win.setContentSize(fitting)
                }
            }
            let targetSize = win.frame.size
            if let screen = self.statusItem?.button?.window?.screen ?? NSScreen.main ?? NSScreen.screens.first {
                let vf = screen.visibleFrame
                let origin = NSPoint(
                    x: round(vf.midX - targetSize.width / 2),
                    y: round(vf.midY - targetSize.height / 2)
                )
                win.setFrame(NSRect(origin: origin, size: targetSize), display: false, animate: false)
            } else {
                win.center()
            }
            NSApp.setActivationPolicy(.regular)
            win.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
        } else {
            NSApp.setActivationPolicy(.regular)
            NSApp.activate(ignoringOtherApps: true)
        }
    }

    /// Clic sull'icona nel Dock (o riapertura da Finder/Spotlight) con l'app già aperta:
    /// mostra le Impostazioni. Se sono già aperte le porta solo davanti, senza ricentrarle.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if let win = settingsWindow, win.isVisible {
            closePanel()
            closeContextPanel()
            NSApp.activate(ignoringOtherApps: true)
            win.makeKeyAndOrderFront(nil)
        } else {
            openSettings()
        }
        return false
    }

    nonisolated func windowWillClose(_ notification: Notification) {
        // Bounce to the main actor since the protocol method is nonisolated.
        Task { @MainActor in
            guard let window = notification.object as? NSWindow,
                  window == self.settingsWindow else { return }
            if self.settingsHoldsConnection {
                self.model.releaseConnection()
                self.settingsHoldsConnection = false
            }
            // Revert to menu-bar-only mode now that no window is visible.
            NSApp.setActivationPolicy(.accessory)
        }
    }

    // MARK: - Resources

    private static let iconSize = NSSize(width: 18, height: 18)

    /// Raw template glyph loaded once from the resource bundle. Kept as a
    /// template image so it follows the menu bar tint when used without a
    /// badge (Off/Unknown ANC).
    private static let budsTemplate: NSImage? = {
        for bundle in [Bundle.main, Bundle.module] {
            if let url = bundle.url(forResource: "BudsTemplate", withExtension: "png"),
               let img = NSImage(contentsOf: url) {
                img.isTemplate = true
                return img
            }
        }
        return nil
    }()

    /// Compose the menu-bar icon with optional badges:
    /// - `ancBadge`: bottom-right colored dot reflecting current ANC state.
    /// - `lowBattery`: top-right red dot when any source is below the
    ///   notifier's threshold. Stays visible regardless of the popover state.
    /// When neither badge is set, returns the bare template so AppKit keeps
    /// handling tinting and click-inversion natively.
    private static func budsIcon(ancBadge: NSColor?, lowBattery: Bool, connected: Bool) -> NSImage? {
        guard let template = budsTemplate else { return nil }
        let style = UserDefaults.standard.string(forKey: Self.lowBatteryIconStyleKey) ?? "sideBattery"
        let useSide = lowBattery && style == "sideBattery"
        let useRed = lowBattery && style == "tintRed"
        let base = iconSize
        let sideW: CGFloat = useSide ? 16 : 0
        let total = NSSize(width: base.width + sideW, height: base.height)
        let composite = NSImage(size: total, flipped: false) { rect in
            let ir = NSRect(x: 0, y: 0, width: base.width, height: base.height)
            let ts = template.size
            let sc = (ts.width > 0 && ts.height > 0) ? min(ir.width / ts.width, ir.height / ts.height) : 1
            let dr = (ts.width > 0 && ts.height > 0)
                ? NSRect(x: ir.midX - ts.width*sc/2, y: ir.midY - ts.height*sc/2, width: ts.width*sc, height: ts.height*sc)
                : ir
            (useRed ? NSColor.systemRed : (connected ? .labelColor : NSColor.labelColor.withAlphaComponent(0.45))).setFill()
            dr.fill()
            template.draw(in: dr, from: .zero, operation: .destinationIn, fraction: 1.0)
            if let badge = ancBadge {
                let d: CGFloat = 7, ins: CGFloat = 0.5
                drawBadgeDot(in: NSRect(x: ir.maxX - d - ins, y: ir.minY + ins, width: d, height: d), color: badge)
            }
            if useSide {
                let cfg = NSImage.SymbolConfiguration(pointSize: 10.5, weight: .semibold)
                    .applying(NSImage.SymbolConfiguration(paletteColors: [.systemRed]))
                if let sym = NSImage(systemSymbolName: "battery.25percent", accessibilityDescription: nil)?.withSymbolConfiguration(cfg) {
                    let ss = sym.size
                    let ssc = min(14 / ss.width, 11 / ss.height)
                    let w = ss.width * ssc, h = ss.height * ssc
                    sym.draw(in: NSRect(x: base.width + (sideW - w) / 2, y: rect.midY - h / 2, width: w, height: h), from: .zero, operation: .sourceOver, fraction: 1.0)
                }
            }
            return true
        }
        composite.size = total
        composite.cacheMode = .never
        composite.isTemplate = false
        return composite
    }

    /// Punch a transparent halo + fill a colored dot. Shared by the ANC and
    /// low-battery badges so they look consistent when both are visible.
    private static func drawBadgeDot(in dotRect: NSRect, color: NSColor) {
        let haloRect = dotRect.insetBy(dx: -1.5, dy: -1.5)
        NSColor.clear.setFill()
        let halo = NSBezierPath(ovalIn: haloRect)
        NSGraphicsContext.current?.cgContext.setBlendMode(.clear)
        halo.fill()
        NSGraphicsContext.current?.cgContext.setBlendMode(.normal)

        color.setFill()
        NSBezierPath(ovalIn: dotRect).fill()
    }

    private static func drawLowBatteryBadge(in badgeRect: NSRect, color: NSColor) {
        // Micro-alone stretto: stacca la batteria dal bianco del case senza bucare troppo
        let haloRect = badgeRect.insetBy(dx: -0.7, dy: -0.7)
        NSGraphicsContext.current?.cgContext.setBlendMode(.clear)
        NSBezierPath(roundedRect: haloRect, xRadius: 1.8, yRadius: 1.8).fill()
        NSGraphicsContext.current?.cgContext.setBlendMode(.normal)

        let config = NSImage.SymbolConfiguration(pointSize: 8.0, weight: .bold)
            .applying(NSImage.SymbolConfiguration(paletteColors: [color]))
        guard let symbol = NSImage(systemSymbolName: "battery.25percent", accessibilityDescription: nil)?
            .withSymbolConfiguration(config) else { return }

        let sSize = symbol.size
        let scale = min(badgeRect.width / sSize.width, badgeRect.height / sSize.height)
        let w = sSize.width * scale
        let h = sSize.height * scale
        let drawRect = NSRect(
            x: badgeRect.midX - w / 2,
            y: badgeRect.midY - h / 2,
            width: w,
            height: h
        )
        symbol.draw(in: drawRect, from: .zero, operation: .sourceOver, fraction: 1.0)
    }
}


private struct GlassContextMenuView: View {
    let onReconnect: () -> Void
    let onSettings: () -> Void
    let onQuit: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            menuRow(title: String(localized: "Reconnect"), shortcut: nil, action: onReconnect)
            Divider()
                .padding(.vertical, 3)
                .padding(.horizontal, 8)
            menuRow(title: String(localized: "Settings…"), shortcut: "⌘,", action: onSettings)
            Divider()
                .padding(.vertical, 3)
                .padding(.horizontal, 8)
            menuRow(title: String(localized: "Quit Pixel Buds Bar"), shortcut: "⌘Q", action: onQuit)
        }
        .padding(6)
        .frame(width: 220)
        .modifier(ContextGlassModifier())
    }

    private func menuRow(title: String, shortcut: String?, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Text(title)
                    .font(.system(size: 13, weight: .regular))
                    .foregroundStyle(.primary)
                Spacer()
                if let shortcut {
                    Text(shortcut)
                        .font(.system(size: 12, weight: .regular))
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .buttonStyle(GlassMenuButtonStyle())
    }
}

private struct GlassMenuButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(configuration.isPressed ? .white.opacity(0.20) : .clear)
            )
    }
}

private struct ContextGlassModifier: ViewModifier {
    func body(content: Content) -> some View {
        if #available(macOS 26.0, *) {
            content
                
                .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .strokeBorder(
                            LinearGradient(
                                colors: [
                                    .white.opacity(0.55),
                                    .white.opacity(0.10),
                                    .white.opacity(0.06),
                                    .white.opacity(0.35)
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: 0.75
                        )
                )
        } else {
            content
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color(nsColor: NSColor.windowBackgroundColor)))
        }
    }
}


@MainActor
func relaunchPixelBudsBar() {
    UserDefaults.standard.set(true, forKey: "pixelBudsBar.reopenSettings")
    UserDefaults.standard.synchronize()
    let path = Bundle.main.bundlePath
    let pid = ProcessInfo.processInfo.processIdentifier
    let task = Process()
    task.executableURL = URL(fileURLWithPath: "/bin/sh")
    task.arguments = ["-c", "while kill -0 \(pid) 2>/dev/null; do sleep 0.1; done; sleep 0.3; open -n \"\(path)\""]
    try? task.run()
    DispatchQueue.main.async { NSApp.terminate(nil) }
}
