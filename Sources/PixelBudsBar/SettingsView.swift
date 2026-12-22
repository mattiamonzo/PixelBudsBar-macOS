import SwiftUI
import KeyboardShortcuts

import MaestroIOBluetooth

// MARK: - Tab enum

private enum SettingsTab: String, CaseIterable, Identifiable {
    case general  = "General"
    case controls = "Controls"
    case audio    = "Audio"
    case about    = "About"

    var id: String { rawValue }

    var localizedLabel: LocalizedStringKey {
        switch self {
        case .general:  return "General"
        case .controls: return "Controls"
        case .audio:    return "Audio"
        case .about:    return "About"
        }
    }

    var icon: String {
        switch self {
        case .general:  return "gearshape.fill"
        case .controls: return "hand.tap.fill"
        case .audio:    return "waveform"
        case .about:    return "info.circle.fill"
        }
    }

    var tint: Color {
        switch self {
        case .general:  return .gray
        case .controls: return .orange
        case .audio:    return .pink
        case .about:    return .blue
        }
    }
}

/// Quadratino colorato con simbolo bianco, come in Impostazioni di Sistema.
private struct SidebarIcon: View {
    let symbol: String
    let tint: Color

    private var size: CGFloat { symbol.hasPrefix("battery") ? 11 : 12.5 }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 6, style: .continuous)
        Image(systemName: symbol)
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(.white)
            .shadow(color: .black.opacity(0.18), radius: 0.5, y: 0.5)
            .frame(width: 24, height: 24)
            .background(shape.fill(tint.gradient))
            .overlay(shape.strokeBorder(.white.opacity(0.28), lineWidth: 0.5))
            .shadow(color: .black.opacity(0.22), radius: 1, y: 0.5)
    }
}

// MARK: - Root

struct SettingsView: View {
    @ObservedObject var model: BudsViewModel
    @ObservedObject var loginItem: LoginItemManager
    let notifier: LowBatteryNotifier

    @AppStorage(AppDelegate.autoOpenOnLaunchKey) private var autoOpenOnLaunch = true
    @AppStorage("pixelBudsBar.showPercentInMenuBar") private var showPercentInMenuBar = false
    @AppStorage(AppDelegate.popoverThemeKey) private var popoverTheme = "system"
    @AppStorage("pixelBudsBar.showCaseInMenuBar") private var showCaseInMenuBar = false
    @AppStorage(LowBatteryNotifier.thresholdKey) private var lowBatteryThreshold = 15
    @State private var needsRestart = false
    @AppStorage("namingStyle") private var namingStyle = "google"
    @State private var language: String = SettingsView.currentLanguageCode()
    @State private var selectedTab: SettingsTab? = .general

    var body: some View {
        NavigationSplitView {
            // `id: \.self` is the key bit: it makes the row identity match
            // the selection binding type (SettingsTab?) so clicks actually
            // update $selectedTab. Without it the shorthand picks up
            // Identifiable.ID (String) and clicks compile but never track.
            List(SettingsTab.allCases, id: \.self, selection: $selectedTab) { tab in
                HStack(spacing: 10) {
                    SidebarIcon(symbol: tab.icon, tint: tab.tint)
                    Text(tab.localizedLabel)
                }
                .padding(.vertical, 3)
            }
            .safeAreaInset(edge: .bottom) {
                sidebarFooter
            }
            .navigationSplitViewColumnWidth(min: 185, ideal: 200, max: 220)
        } detail: {
            detailContent
        }
        .navigationSplitViewStyle(.balanced)
        .frame(minWidth: 680, idealWidth: 720, minHeight: 560, idealHeight: 680)
        .onAppear { Task { @MainActor in loginItem.refresh() } }
    }

    // MARK: Detail scaffold

    @ViewBuilder
    private var detailContent: some View {
        VStack(spacing: 0) {
            // Persistent non-scrolling area: connection state (when notable) + banners
            statusAndBanners
            // Per-tab scrollable content
            switch selectedTab ?? .general {
            case .general:  generalTab
            case .controls: controlsTab
            case .audio:    audioTab
            case .about:    aboutTab
            }
        }
    }

    /// Shows a non-scrolling Form section at the top of the detail pane when
    /// there is something worth surfacing: we're not yet connected (so the user
    /// knows why controls are greyed), there's an active write error, or the
    /// buds are in the case. While fully connected and error-free the header is
    /// hidden entirely — letting the tab content breathe.
    @ViewBuilder
    private var statusAndBanners: some View {
        let showConnection = model.connectionState != .connected
        let showError      = model.lastWriteError != nil
        let showInCase     = model.snapshot?.bothInCase == true && selectedTab != .general && selectedTab != .about

        if showConnection || showError || showInCase {
            Form {
                if showConnection { connectionSection }
                if showError      { writeErrorBanner }
                if showInCase     { inCaseBanner }
            }
            .formStyle(.grouped)
            .toggleStyle(.switch)
            .scrollDisabled(true)
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: - General tab

    @AppStorage("showConversationDetectionButton") private var showConversationDetectionButton = true
    @AppStorage("monochromeStyle") private var monochromeStyle = false

    private func friendlyError(_ raw: String) -> String {
        let low = raw.lowercased()
        if low.contains("errordomain=") || low.contains("userinfo=") || low.contains("smappserviceerrordomain") || low.contains("operation not permitted") {
            return String(localized: "macOS blocked this action. Move PixelBudsBar to Applications or check System Settings.")
        }
        if low.contains("rfcomm") || low.contains("iobluetooth") || low.contains("socket") || low.contains("timeout") {
            return String(localized: "Bluetooth connection issue. Turn Bluetooth off and on, then try again.")
        }
        return raw
    }

    private var generalTab: some View {
        Form {
            aboutHeaderSection
            Section("Startup and behavior") {
                Toggle(isOn: Binding(
                    get: { loginItem.state == .enabled || loginItem.state == .requiresApproval },
                    set: { loginItem.setEnabled($0) }
                )) {
                    labeledRow(String(localized: "Launch at login"), loginItemSubtitle)
                }
                if loginItem.state == .requiresApproval {
                    HStack {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                        Text("Approval required in System Settings.", comment: "Login item approval prompt")
                            .font(.caption)
                        Spacer()
                        Button(String(localized: "Open Login Items", comment: "Button to open Login Items settings")) {
                            loginItem.openLoginItemsSettings()
                        }
                    }
                }
                if let err = loginItem.lastError {
                    Text(friendlyError(err)).font(.caption).foregroundStyle(.orange)
                }
                
                Toggle(isOn: $autoOpenOnLaunch) {
                    labeledRow(
                        String(localized: "Open popover at launch"),
                        String(localized: "Shows the popover right at launch (after about half a second) with battery and connection. Off: starts quietly, only the menu-bar icon.")
                    )
                }
                Picker(selection: languageBinding) {
                    Text(String(localized: "Follow system")).tag("system")
                    Text(verbatim: "Italiano").tag("it")
                    Text(verbatim: "English").tag("en")
                    Text(verbatim: "Deutsch").tag("de")
                    Text(verbatim: "Español").tag("es")
                    Text(verbatim: "Français").tag("fr")
                    Text(verbatim: "日本語").tag("ja")
                } label: {
                    labeledRow(
                        String(localized: "Language"),
                        "Per rendere attiva la nuova lingua è necessario riavviare l'app."
                    )
                }
                .pickerStyle(.menu)
                if needsRestart {
                    HStack(spacing: 8) {
                        Image(systemName: "arrow.clockwise.circle.fill")
                            .foregroundStyle(.orange)
                        Text("Riavvio richiesto per applicare le modifiche.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button("Riavvia ora") {
                            relaunchPixelBudsBar()
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                    }
                    .padding(.vertical, 2)
                }
            }
            Section("Appearance and popover") {
                Picker(String(localized: "Popover theme"), selection: $popoverTheme) {
                    Text(String(localized: "System")).tag("system")
                    Text(String(localized: "Light")).tag("light")
                    Text(String(localized: "Dark")).tag("dark")
                }
                .pickerStyle(.segmented)
                Picker("Stile nomi controlli", selection: $namingStyle) {
                    Text("Apple").tag("apple")
                    Text("Google").tag("google")
                }
                .pickerStyle(.segmented)
                Toggle(isOn: $showConversationDetectionButton) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(String(localized: "Show conversation detection in popover"))
                        Text(String(localized: "Displays the quick toggle button in the popover header."))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .pickerStyle(.segmented)
            }
            Section("Menu bar") {
                Toggle(isOn: Binding(
                    get: { !monochromeStyle },
                    set: { monochromeStyle = !$0 }
                )) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(String(localized: "Show mode dot in menu bar"))
                        Text(String(localized: "Shows the colored ANC mode dot in the menu bar icon. Turn off to use a single accent color in the popover."))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                Toggle(isOn: $showPercentInMenuBar) {
                    labeledRow(
                        String(localized: "Battery percentage in menu bar"),
                        String(localized: "Shows the lower of the left and right bud levels next to the icon. Hidden when not connected.")
                    )
                }
                Toggle(isOn: $showCaseInMenuBar) {
                    labeledRow(
                        String(localized: "Include case in menu bar"),
                        String(localized: "Also considers the case level when calculating the lowest percentage shown.")
                    )
                }
                .disabled(!showPercentInMenuBar)
            }
            Section("Battery and notifications") {
                Toggle(isOn: Binding(
                    get: { model.backgroundMonitoringEnabled },
                    set: { model.setBackgroundMonitoring($0) }
                )) {
                    labeledRow(
                        String(localized: "Background battery monitoring"),
                        String(localized: "Keeps the connection to the buds open even when the popover is closed, so battery, menu-bar icon and alerts stay up to date. When off, the connection stays open only while the popover or settings are open.")
                    )
                }
                Toggle(isOn: Binding(
                    get: { notifier.isEnabled },
                    set: { notifier.isEnabled = $0 }
                )) {
                    labeledRow(
                        String(localized: "Low battery notifications"),
                        String(localized: "Notifies you when a bud drops to the selected threshold or below (case at 49%). Anything charging is skipped. Needs background monitoring while the popover is closed.")
                    )
                }
                Picker(String(localized: "Notification threshold"), selection: $lowBatteryThreshold) {
                    ForEach(LowBatteryNotifier.thresholdOptions, id: \.self) { value in
                        Text("\(value)%").tag(value)
                    }
                }
                .pickerStyle(.segmented)
                .disabled(!notifier.isEnabled)
            }
        }
        .formStyle(.grouped)
            .toggleStyle(.switch)
    }

    // MARK: - Sidebar footer

    private var sidebarFooter: some View {
        Button(role: .destructive) {
            NSApp.terminate(nil)
        } label: {
            Label(String(localized: "Quit Pixel Buds Bar"), systemImage: "power")
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.bordered)
        .tint(.red)
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
    }

    // MARK: - About header + diagnostics

    private var appVersionString: String {
        let info = Bundle.main.infoDictionary
        let v = info?["CFBundleShortVersionString"] as? String ?? "?"
        let b = info?["CFBundleVersion"] as? String ?? "?"
        if let ts = info?["BuildTimestamp"] as? String, !ts.isEmpty {
            return "\(v) (\(b)) · \(ts)"
        }
        return "\(v) (\(b))"
    }

    @ViewBuilder
    private var aboutHeaderSection: some View {
        Section {
            HStack(spacing: 14) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .frame(width: 48, height: 48)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: "Pixel Buds Bar")
                        .font(.title3.weight(.semibold))
                }
            }
            .padding(.vertical, 4)
        }
    }

    private func exportLogs() {
        let panel = NSSavePanel()
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd_HH-mm-ss"
        panel.nameFieldStringValue = "PixelBudsBar-log-\(formatter.string(from: Date())).txt"
        panel.allowedContentTypes = [.plainText]
        panel.canCreateDirectories = true

        let header = diagnosticsText()
        let activeError: String? = {
            if let err = loginItem.lastError, !err.isEmpty { return err }
            if case .error(let msg) = model.connectionState { return msg }
            return nil
        }()

        NSApp.activate(ignoringOtherApps: true)
        panel.begin { response in
            guard response == .OK, let url = panel.url else { return }
            DispatchQueue.global(qos: .userInitiated).async {
                let systemLog = Self.fetchSystemLogs()
                var sections: [String] = [header]
                if let activeError {
                    sections.append("=== Active Error ===\n\(activeError)")
                }
                sections.append("=== System Log (last 10m, process == PixelBudsBar) ===\n\(systemLog)")
                let body = sections.joined(separator: "\n\n") + "\n"
                try? body.write(to: url, atomically: true, encoding: .utf8)
            }
        }
    }
    private static func fetchSystemLogs() -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/log")
        process.arguments = [
            "show",
            "--last", "10m",
            "--style", "compact",
            "--predicate", "process == \"PixelBudsBar\""
        ]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        do {
            try process.run()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            let text = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return text.isEmpty ? "(no log entries found in the last 10 minutes)" : text
        } catch {
            return "(failed to read system log: \(error.localizedDescription))"
        }
    }

    /// Testo da incollare in una segnalazione. Niente numeri di serie.
    private func diagnosticsText() -> String {
        let iso = ISO8601DateFormatter()
        var out: [String] = []
        out.append("Pixel Buds Bar \(appVersionString)")
        out.append("macOS \(ProcessInfo.processInfo.operatingSystemVersionString)")
        out.append("Generated: \(iso.string(from: Date()))")
        out.append("Language: \(Locale.preferredLanguages.first ?? "-")")
        out.append("")
        out.append("Connection: \(String(describing: model.connectionState))")
        out.append("Live data: \(model.showsLiveData)  Link stuck: \(model.linkStuck)")
        out.append("Background monitoring: \(model.backgroundMonitoringEnabled)")
        out.append("Open popover at launch: \(autoOpenOnLaunch)  Percent in menu bar: \(showPercentInMenuBar)")
        if let err = model.lastWriteError { out.append("Last write error: \(err)") }
        if let s = model.snapshot {
            let since = s.staleSince.map { iso.string(from: $0) } ?? "-"
            out.append("")
            out.append("Device: \(model.snapshot?.deviceName ?? "-")  Codec: \(model.snapshot?.activeCodec ?? "-")")
            out.append("ANC: \(String(describing: s.anc))  Adaptive supported: \(s.supportsAdaptiveAnc)")
            out.append("Left: \(s.leftBattery)%  charging=\(s.leftCharging)  inCase=\(s.leftInCase)  stale=\(s.leftStale)")
            out.append("Right: \(s.rightBattery)%  charging=\(s.rightCharging)  inCase=\(s.rightInCase)  stale=\(s.rightStale)")
            out.append("Case: \(s.caseBattery)%  charging=\(s.caseCharging)  known=\(s.caseChargingKnown)  stale=\(s.caseStale)")
            out.append("Last update: \(iso.string(from: s.updatedAt))  Stale since: \(since)")
        } else {
            out.append("No data received yet")
        }
        if let info = model.snapshot?.deviceInfo {
            out.append("Firmware: L \(info.firmwareLeft)  R \(info.firmwareRight)  Case \(info.firmwareCase)")
        }
        return out.joined(separator: "\n")
    }


    // MARK: - Controls tab

    private var controlsTab: some View {
        Form {
            Section("Controls") {
                toggleRow(
                    title: String(localized: "Conversation detection"),
                    subtitle: String(localized: "Switches to Transparency mode and pauses media when you start talking."),
                    value: model.snapshot?.conversationDetection,
                    onChange: model.setConversationDetection
                )
                toggleRow(
                    title: String(localized: "In-ear detection"),
                    subtitle: String(localized: "Pause media when an earbud is removed."),
                    value: model.snapshot?.onHeadDetection,
                    onChange: model.setOnHeadDetection
                )
                toggleRow(
                    title: String(localized: "Multipoint"),
                    subtitle: String(localized: "Stay connected to two Bluetooth devices at once."),
                    value: model.snapshot?.multipoint,
                    onChange: model.setMultipoint
                )
                toggleRow(
                    title: String(localized: "Touch controls"),
                    subtitle: String(localized: "Tap, swipe and hold gestures on the earbud stem."),
                    value: model.snapshot?.touchControls,
                    onChange: model.setTouchControls
                )
                toggleRow(
                    title: String(localized: "Mono audio"),
                    subtitle: String(localized: "Send the same mix to both earbuds so a single bud carries everything."),
                    value: model.snapshot?.monoAudio,
                    onChange: model.setMonoAudio
                )
            }
            Section("Hold Gesture") {
                if let gc = model.snapshot?.gestureControl {
                    Picker(String(localized: "Left earbud"), selection: gestureBinding(side: \.left, current: gc.left.type.value)) {
                        Text("Noise control", comment: "Hold gesture option").tag(MaestroPw_RegularActionTarget.actionTargetAncControl)
                        Text("Digital assistant", comment: "Hold gesture option").tag(MaestroPw_RegularActionTarget.actionTargetAssistantQuery)
                    }
                    .pickerStyle(.segmented)
                    Picker(String(localized: "Right earbud"), selection: gestureBinding(side: \.right, current: gc.right.type.value)) {
                        Text("Noise control", comment: "Hold gesture option").tag(MaestroPw_RegularActionTarget.actionTargetAncControl)
                        Text("Digital assistant", comment: "Hold gesture option").tag(MaestroPw_RegularActionTarget.actionTargetAssistantQuery)
                    }
                    .pickerStyle(.segmented)
                    Text("Long-press an earbud to trigger this action.", comment: "Hold gesture caption")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    placeholder(String(localized: "Loading hold gesture…", comment: "Loading placeholder"))
                }
            }
            Section("Noise Control Cycle") {
                if let loop = model.snapshot?.ancGestureLoop {
                    Toggle(String(localized: "Cancellation", comment: "ANC loop mode"), isOn: ancLoopBinding(\.active, current: loop))
                    Toggle(String(localized: "Off", comment: "ANC loop mode"), isOn: ancLoopBinding(\.off, current: loop))
                    Toggle(String(localized: "Transparency", comment: "ANC loop mode"), isOn: ancLoopBinding(\.aware, current: loop))
                    if model.snapshot?.supportsAdaptiveAnc == true {
                        Toggle(String(localized: "Adaptive", comment: "ANC loop mode"), isOn: ancLoopBinding(\.adaptive, current: loop))
                    }
                    Text("Modes the long-press cycles through when hold gesture is set to Noise control.", comment: "ANC cycle caption")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    placeholder(String(localized: "Loading ANC cycle…", comment: "Loading placeholder"))
                }
            }
        }
        .formStyle(.grouped)
            .toggleStyle(.switch)
        .disabled(model.connectionState != .connected)
    }

    // MARK: - Audio tab

    private var audioTab: some View {
        Form {
            EqualizerSection(model: model)
            BalanceSection(model: model)
            HearingHealthSection(model: model)
        }
        .formStyle(.grouped)
            .toggleStyle(.switch)
    }

    // MARK: - About tab

    /// Read-only device information. Shows connection state inline so the user
    /// always has somewhere to check "am I connected?" even when the status
    /// strip at the top of other tabs is hidden.
    private var aboutTab: some View {
        Form {
            if let info = model.snapshot?.deviceInfo {
                Section("Firmware") {
                    infoRow(String(localized: "Left", comment: "Firmware side label"),  info.firmwareLeft)
                    infoRow(String(localized: "Right", comment: "Firmware side label"), info.firmwareRight)
                    if !info.firmwareCase.isEmpty {
                        infoRow(String(localized: "Case", comment: "Case firmware label"), info.firmwareCase)
                    }
                }
                Section("Serials") {
                    infoRow(String(localized: "Left", comment: "Serial side label"),  info.serialLeft,  monospaced: true)
                    infoRow(String(localized: "Right", comment: "Serial side label"), info.serialRight, monospaced: true)
                    if !info.serialCase.isEmpty {
                        infoRow(String(localized: "Case", comment: "Case serial label"), info.serialCase, monospaced: true)
                    }
                }
            } else {
                Section("Firmware") {
                    infoRow(String(localized: "Left", comment: "Firmware side label"), "—")
                    infoRow(String(localized: "Right", comment: "Firmware side label"), "—")
                    infoRow(String(localized: "Case", comment: "Case firmware label"), "—")
                }
                .disabled(true)
                Section("Serials") {
                    infoRow(String(localized: "Left", comment: "Serial side label"), "—", monospaced: true)
                    infoRow(String(localized: "Right", comment: "Serial side label"), "—", monospaced: true)
                    infoRow(String(localized: "Case", comment: "Case serial label"), "—", monospaced: true)
                }
                .disabled(true)
            }

            Section("Shortcuts") {
                HotkeyRecorderRow(String(localized: "Cycle ANC mode"), name: .cycleAnc)
                HotkeyRecorderRow(String(localized: "Toggle conversation detection"), name: .toggleConversationDetection)
            }

            Section("App and diagnostics") {
                infoRow(String(localized: "Version", comment: "Version row label"), appVersionString, monospaced: true)
                HStack(spacing: 10) {
                    Button {
                        exportLogs()
                    } label: {
                        Label(String(localized: "Export logs…"), systemImage: "square.and.arrow.up")
                    }
                    Button {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(diagnosticsText(), forType: .string)
                    } label: {
                        Label(String(localized: "Copy diagnostics"), systemImage: "doc.on.doc")
                    }
                }
            }

        }
        .formStyle(.grouped)
            .toggleStyle(.switch)
    }

    // MARK: - Shared section views

    @ViewBuilder
    private var connectionSection: some View {
        Section {
            switch model.connectionState {
            case .idle, .notConnected:
                Label("Not connected", systemImage: "circle.dotted")
                    .foregroundStyle(.secondary)
            case .connecting:
                HStack(spacing: 6) {
                    ProgressView().controlSize(.small)
                    Text("Connecting…", comment: "Connection state").foregroundStyle(.secondary)
                }
            case .connected:
                HStack(spacing: 6) {
                    Circle().fill(.green).frame(width: 6, height: 6)
                    Text(model.snapshot?.deviceName ?? String(localized: "Pixel Buds"))
                }
            case .error(let message):
                Label(message, systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.orange)
            }

        }
    }

    @ViewBuilder
    private var inCaseBanner: some View {
        Section {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "info.circle")
                    .foregroundStyle(.secondary)
                Text("Buds are in the case. Take one out and wear it to change settings.", comment: "In-case banner")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer()
            }
        }
    }

    @ViewBuilder
    private var writeErrorBanner: some View {
        if let message = model.lastWriteError {
            Section {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                    Text(message)
                        .font(.callout)
                        .foregroundStyle(.orange)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer()
                    Button {
                        model.clearWriteError()
                    } label: {
                        Image(systemName: "xmark")
                    }
                    .buttonStyle(.borderless)
                    .help(String(localized: "Dismiss"))
                }
            }
        }
    }

    // MARK: - Helpers

    @ViewBuilder
    private func labeledRow(_ title: String, _ subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
            Text(subtitle)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }


    private static let languageCodes = ["it", "en", "de", "es", "fr", "ja"]

    private static func currentLanguageCode() -> String {
        if let first = UserDefaults.standard.stringArray(forKey: "AppleLanguages")?.first,
           languageCodes.contains(first) { return first }
        return "system"
    }

    private var languageBinding: Binding<String> {
        Binding(
            get: { language },
            set: { newValue in
                guard newValue != language else { return }
                language = newValue
                if newValue == "system" {
                    UserDefaults.standard.removeObject(forKey: "AppleLanguages")
                } else {
                    UserDefaults.standard.set([newValue], forKey: "AppleLanguages")
                }
                UserDefaults.standard.synchronize()
                withAnimation { needsRestart = true }
            }
        )
    }

    private var loginItemSubtitle: String {
        switch loginItem.state {
        case .enabled:          return String(localized: "Will start automatically when you log in.", comment: "Login item subtitle")
        case .requiresApproval: return String(localized: "Registered, but macOS needs you to approve it.", comment: "Login item subtitle")
        case .notRegistered:    return String(localized: "Off — start the app manually.", comment: "Login item subtitle")
        case .notFound:         return String(localized: "App bundle not found by macOS — try moving it to /Applications.", comment: "Login item subtitle")
        }
    }

    private func infoRow(_ label: String, _ value: String, monospaced: Bool = false) -> some View {
        HStack {
            Text(label)
            Spacer()
            Text(value.isEmpty ? "—" : value)
                .font(monospaced ? .system(.body, design: .monospaced) : .body)
                .foregroundStyle(.secondary)
                .textSelection(.enabled)
        }
    }

    private func placeholder(_ text: String) -> some View {
        HStack(spacing: 6) {
            ProgressView().controlSize(.small)
            Text(text).foregroundStyle(.secondary)
        }
    }

    private func toggleRow(
        title: String,
        subtitle: String,
        value: Bool?,
        onChange: @escaping (Bool) -> Void
    ) -> some View {
        let binding = Binding<Bool>(
            get: { value ?? false },
            set: onChange
        )
        return Toggle(isOn: binding) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .disabled(value == nil || model.connectionState != .connected)
    }

    private func gestureBinding(
        side: WritableKeyPath<MaestroPw_GestureControl, MaestroPw_DeviceGestureControl>,
        current: MaestroPw_RegularActionTarget
    ) -> Binding<MaestroPw_RegularActionTarget> {
        Binding(
            get: { current },
            set: { newValue in
                guard var gc = model.snapshot?.gestureControl else { return }
                gc[keyPath: side].type.value = newValue
                model.setGestureControl(gc)
            }
        )
    }

    private func ancLoopBinding(
        _ keyPath: WritableKeyPath<MaestroPw_AncrGestureLoop, Bool>,
        current loop: MaestroPw_AncrGestureLoop
    ) -> Binding<Bool> {
        Binding(
            get: { loop[keyPath: keyPath] },
            set: { newValue in
                var newLoop = loop
                newLoop[keyPath: keyPath] = newValue
                model.setAncGestureLoop(newLoop)
            }
        )
    }
}

// MARK: - Equalizer

/// 5-band parametric EQ with a live visual bar chart above the sliders.
/// `inProgress` captures the in-flight drag state so we fire exactly one RPC
/// write per gesture (on slider release) instead of one per tick.
private struct EqualizerSection: View {
    @ObservedObject var model: BudsViewModel
    @State private var inProgress: MaestroPw_EqBands? = nil

    var body: some View {
        Section("Equalizer") {
            presetPicker
            volumeEqToggle
            if let bands = effectiveBands {
                // Mini bar chart — gives immediate visual feedback as you drag.
                EqVisual(bands: bands)
                    .listRowSeparator(.hidden)
                slider(label: String(localized: "Low bass", comment: "EQ band label"),    keyPath: \.lowBass,    current: bands.lowBass)
                slider(label: String(localized: "Bass", comment: "EQ band label"),        keyPath: \.bass,       current: bands.bass)
                slider(label: String(localized: "Mid", comment: "EQ band label"),         keyPath: \.mid,        current: bands.mid)
                slider(label: String(localized: "Treble", comment: "EQ band label"),      keyPath: \.treble,     current: bands.treble)
                slider(label: String(localized: "Upper treble", comment: "EQ band label"),keyPath: \.upperTreble,current: bands.upperTreble)
                HStack {
                    Text("Each band ranges from -6 dB to +6 dB.", comment: "EQ caption")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button(String(localized: "Reset to flat", comment: "EQ reset button")) {
                        var flat = MaestroPw_EqBands()
                        flat.lowBass = 0; flat.bass = 0; flat.mid = 0
                        flat.treble = 0; flat.upperTreble = 0
                        inProgress = nil
                        model.setEq(flat)
                    }
                }
            } else {
                HStack(spacing: 6) {
                    ProgressView().controlSize(.small)
                    Text("Loading equalizer…", comment: "Loading placeholder").foregroundStyle(.secondary)
                }
            }
        }
        .disabled(model.connectionState != .connected)
    }

    /// A menu-style picker that shows the active named preset (or "Custom" when
    /// the sliders are in a user-adjusted state). Selecting a preset writes all
    /// five bands at once and clears any in-flight drag state.
    @ViewBuilder
    private var presetPicker: some View {
        let selectedID = inProgress != nil ? "custom" : (model.snapshot?.eqPreset?.id ?? "custom")
        Picker("Preset", selection: Binding<String>(
            get: { selectedID },
            set: { id in
                inProgress = nil
                if let preset = EqPreset.all.first(where: { $0.id == id }) {
                    model.setEqPreset(preset)
                }
            }
        )) {
            ForEach(EqPreset.all) { preset in
                Text(preset.displayName).tag(preset.id)
            }
            Divider()
            Text(String(localized: "Custom")).tag("custom")
        }
        .pickerStyle(.menu)
        .disabled(model.snapshot?.eq == nil || model.connectionState != .connected)
    }

    private var effectiveBands: MaestroPw_EqBands? {
        inProgress ?? model.snapshot?.eq
    }

    @ViewBuilder
    private var volumeEqToggle: some View {
        let value = model.snapshot?.volumeEqEnabled
        Toggle(isOn: Binding(
            get: { value ?? false },
            set: { model.setVolumeEqEnabled($0) }
        )) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Volume EQ", comment: "Volume EQ toggle title")
                Text("Boost bass automatically at low volume.", comment: "Volume EQ caption")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .disabled(value == nil || model.connectionState != .connected)
    }

    private func slider(
        label: String,
        keyPath: WritableKeyPath<MaestroPw_EqBands, Float>,
        current: Float
    ) -> some View {
        HStack {
            Text(label)
                .frame(width: 110, alignment: .leading)
            Slider(
                value: Binding(
                    get: { Double(effectiveBands?[keyPath: keyPath] ?? 0) },
                    set: { newValue in
                        var bands = effectiveBands ?? MaestroPw_EqBands()
                        bands[keyPath: keyPath] = Float(newValue)
                        inProgress = bands
                    }
                ),
                in: -6...6,
                onEditingChanged: { editing in
                    guard !editing, let bands = inProgress else { return }
                    model.setEq(bands)
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                        if inProgress == bands { inProgress = nil }
                    }
                }
            )
            Text(String(format: "%+.1f dB", current))
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
                .frame(width: 56, alignment: .trailing)
        }
    }
}

// MARK: - EQ Visual

/// Five-band bar chart rendered above the EQ sliders. Positive boosts grow
/// upward from the centre line; cuts grow downward. The bars animate smoothly
/// as `bands` changes (slider drag, preset switch, remote settings update).
private struct EqVisual: View {
    let bands: MaestroPw_EqBands

    private var values: [(label: String, value: Float)] {[
        (String(localized: "Low bass", comment: "EQ band label"),     bands.lowBass),
        (String(localized: "Bass", comment: "EQ band label"),         bands.bass),
        (String(localized: "Mid", comment: "EQ band label"),          bands.mid),
        (String(localized: "Treble", comment: "EQ band label"),       bands.treble),
        (String(localized: "Upper treble", comment: "EQ band label"), bands.upperTreble),
    ]}

    var body: some View {
        HStack(spacing: 0) {
            ForEach(values, id: \.label) { item in
                EqBarView(label: item.label, value: item.value)
                    .frame(maxWidth: .infinity)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(Color.primary.opacity(0.04))
        )
    }
}

/// Single vertical bar centred on a zero line. Uses a fixed-height three-zone
/// layout (positive zone / centre line / negative zone) so positive and
/// negative bars animate independently without repositioning each other.
private struct EqBarView: View {
    let label: String
    let value: Float  // -6 … +6 dB

    private let halfPx: CGFloat = 28   // height of each half-zone

    private var posH: CGFloat { value > 0 ? CGFloat( value) / 6.0 * halfPx : 0 }
    private var negH: CGFloat { value < 0 ? CGFloat(-value) / 6.0 * halfPx : 0 }

    var body: some View {
        VStack(spacing: 4) {
            VStack(spacing: 0) {
                // Positive zone — bar anchored at its bottom (the centre line)
                ZStack(alignment: .bottom) {
                    Color.clear.frame(height: halfPx)
                    if posH > 0 {
                        RoundedRectangle(cornerRadius: 2)
                            .fill(Color.accentColor)
                            .frame(width: 12, height: posH)
                    }
                }

                // Centre line
                Color.secondary.opacity(0.25)
                    .frame(height: 1)

                // Negative zone — bar anchored at its top (the centre line)
                ZStack(alignment: .top) {
                    Color.clear.frame(height: halfPx)
                    if negH > 0 {
                        RoundedRectangle(cornerRadius: 2)
                            .fill(Color.accentColor.opacity(0.5))
                            .frame(width: 12, height: negH)
                    }
                }
            }
            .animation(.spring(duration: 0.2), value: value)

            Text(label)
                .font(.system(size: 9, weight: .medium))
                .foregroundStyle(.secondary)
        }
    }
}

// MARK: - Balance

/// Volume asymmetry between left and right earbud. Wire format: Int32 0…200,
/// even = left bias, odd = right bias, raw/2 = magnitude. Surfaced as
/// -100…+99 centred at 0.
private struct BalanceSection: View {
    @ObservedObject var model: BudsViewModel
    @State private var inProgress: Int? = nil

    var body: some View {
        Section("Balance") {
            let hasBalance = model.snapshot?.volumeAsymmetry != nil
            let raw = model.snapshot?.volumeAsymmetry ?? 0
            let displayed = inProgress ?? Self.userValue(fromRaw: raw)
            HStack(spacing: 8) {
                Text("L").foregroundStyle(.secondary)
                Slider(
                    value: Binding(
                        get: { Double(displayed) },
                        set: { inProgress = Int($0.rounded()) }
                    ),
                    in: -100...100,
                    onEditingChanged: { editing in
                        guard !editing, let v = inProgress else { return }
                        model.setVolumeAsymmetry(Self.raw(fromUserValue: min(max(v, -100), 99)))
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                            if inProgress == v { inProgress = nil }
                        }
                    }
                )
                .labelsHidden()
                Text("R").foregroundStyle(.secondary)
            }
            Text(hasBalance ? Self.label(for: displayed) : "—")
                .font(.caption)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .center)
            HStack {
                Text("Bias playback towards one earbud. If L/R seems swapped on your firmware, let me know.", comment: "Balance caption")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Button(String(localized: "Center", comment: "Balance reset button")) {
                    inProgress = nil
                    model.setVolumeAsymmetry(0)
                }
                .disabled(!hasBalance)
            }
        }
        .disabled(model.connectionState != .connected)
    }

    static func userValue(fromRaw raw: Int32) -> Int {
        let r = Int(raw)
        let magnitude = r / 2
        let isRightBias = r % 2 == 1
        return isRightBias ? magnitude : -magnitude
    }

    static func raw(fromUserValue v: Int) -> Int32 {
        let mag = abs(v)
        return Int32(mag * 2 + (v > 0 ? 1 : 0))
    }

    private static func label(for value: Int) -> String {
        if value == 0 { return String(localized: "Centered", comment: "Balance centered label") }
        if value < 0  { return String(localized: "Left +\(-value)%", comment: "Balance left bias label") }
        return String(localized: "Right +\(value)%", comment: "Balance right bias label")
    }
}

// MARK: - Hearing Health Section

private struct HearingHealthSection: View {
    @ObservedObject var model: BudsViewModel

    var body: some View {
        Section("Hearing Health") {
            volumeExposureToggle
        }
    }

    @ViewBuilder
    private var volumeExposureToggle: some View {
        if let enabled = model.snapshot?.volumeExposureNotifications {
            Toggle(isOn: Binding(
                get: { enabled },
                set: { model.setVolumeExposureNotifications($0) }
            )) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Loud volume warnings", comment: "Hearing health toggle title")
                    Text("Notifies you after prolonged listening at high volume.",
                         comment: "Hearing health toggle subtitle")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        } else {
            HStack {
                Text("Loud volume warnings", comment: "Hearing health toggle title")
                Spacer()
                ProgressView().controlSize(.small)
            }
        }

    }
}

