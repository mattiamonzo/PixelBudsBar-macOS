import SwiftUI
import OSLog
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
    var size: CGFloat = 24

    var body: some View {
        let radius = size * 0.25
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        Image(systemName: symbol)
            .font(.system(size: size * 0.54, weight: .semibold))
            .foregroundStyle(.white)
            .shadow(color: .black.opacity(0.18), radius: 0.5, y: 0.5)
            .frame(width: size, height: size)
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
    @AppStorage(LowBatteryNotifier.enabledKey) private var lowBatteryNotificationsEnabled = true
    @AppStorage(LowBatteryNotifier.thresholdKey) private var lowBatteryThreshold = 15
    @AppStorage("showConversationDetectionButton") private var showConversationDetectionButton = true
    @AppStorage("monochromeStyle") private var monochromeStyle = false
    @AppStorage("namingStyle") private var namingStyle = "google"
    @AppStorage(AppDelegate.lowBatteryIconStyleKey) private var lowBatteryIconStyle = "sideBattery"

    @State private var needsRestart = false
    @State private var exportStatus: String? = nil
    @State private var language: String = SettingsView.currentLanguageCode()
    @State private var selectedTab: SettingsTab? = .general

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            Divider()
            page
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear {
            applyWindowAppearance()
            Task { @MainActor in loginItem.refresh() }
        }
        .onChange(of: popoverTheme) { _, _ in
            applyWindowAppearance()
        }
    }

    // MARK: - Sidebar

    private var sidebar: some View {
        VStack(spacing: 4) {
            ForEach(SettingsTab.allCases) { tab in
                Button {
                    selectedTab = tab
                } label: {
                    HStack(spacing: 10) {
                        SidebarIcon(symbol: tab.icon, tint: tab.tint)
                        Text(tab.localizedLabel)
                        Spacer()
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(selectedTab == tab ? Color.primary.opacity(0.10) : Color.clear)
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            Spacer()
            sidebarFooter
        }
        .padding(.horizontal, 8)
        .padding(.top, 12)
        .frame(width: 200)
    }

    // MARK: - Page (un solo Form per pagina)

    private var page: some View {
        let tab = selectedTab ?? .general
        return VStack(spacing: 0) {
            HStack(spacing: 12) {
                SidebarIcon(symbol: tab.icon, tint: tab.tint, size: 30)
                Text(tab.localizedLabel)
                    .font(.title.weight(.bold))
                Spacer()
            }
            .padding(.horizontal, 22)
            .padding(.top, 18)

            Form {
                if model.connectionState != .connected { connectionSection }
                if model.lastWriteError != nil { writeErrorBanner }
                if model.snapshot?.bothInCase == true && (tab == .controls || tab == .audio) {
                    inCaseBanner
                }
                switch tab {
                case .general:  generalTab
                case .controls: controlsTab
                case .audio:    audioTab
                case .about:    aboutTab
                }
            }
            .formStyle(.grouped)
            .toggleStyle(.switch)
            .id(tab)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private func applyWindowAppearance() {
        let appearance: NSAppearance?
        switch popoverTheme {
        case "light": appearance = NSAppearance(named: .aqua)
        case "dark":  appearance = NSAppearance(named: .darkAqua)
        default:      appearance = nil
        }
        for window in NSApp.windows {
            let className = NSStringFromClass(type(of: window))
            if className.contains("StatusBarWindow") { continue }
            window.appearance = appearance
        }
    }

    // MARK: - General tab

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
        Group {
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
                Toggle(isOn: $lowBatteryNotificationsEnabled) {
                    labeledRow(
                        String(localized: "Low battery notifications"),
                        String(localized: "Notifies you when an earbud or the case drops to the selected threshold or below. Anything charging is skipped. Needs background monitoring while the popover is closed.")
                    )
                }
                Picker(String(localized: "Notification threshold"), selection: $lowBatteryThreshold) {
                    ForEach(LowBatteryNotifier.thresholdOptions, id: \.self) { value in
                        Text("\(value)%").tag(value)
                    }
                }
                .pickerStyle(.segmented)
                .disabled(!lowBatteryNotificationsEnabled)
            }

            Section("Menu bar") {
                Toggle(isOn: Binding(
                    get: { !monochromeStyle },
                    set: { monochromeStyle = !$0 }
                )) {
                    labeledRow(
                        String(localized: "Show mode dot in menu bar"),
                        String(localized: "Shows the colored ANC mode dot in the menu bar icon. Turn off to use a single accent color in the popover.")
                    )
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

                Picker(String(localized: "Low battery in menu bar"), selection: $lowBatteryIconStyle) {
                    Text(String(localized: "None")).tag("none")
                    Text(String(localized: "Icon + battery")).tag("sideBattery")
                    Text(String(localized: "Red icon")).tag("tintRed")
                }
                .pickerStyle(.segmented)
            }

            Section("Appearance") {
                Picker(String(localized: "Theme"), selection: $popoverTheme) {
                    Text(String(localized: "System")).tag("system")
                    Text(String(localized: "Light")).tag("light")
                    Text(String(localized: "Dark")).tag("dark")
                }
                .pickerStyle(.segmented)

                Picker(String(localized: "Control naming style"), selection: $namingStyle) {
                    Text(verbatim: "Apple").tag("apple")
                    Text(verbatim: "Google").tag("google")
                }
                .pickerStyle(.segmented)

                Toggle(isOn: $showConversationDetectionButton) {
                    labeledRow(
                        String(localized: "Show conversation detection in popover"),
                        String(localized: "Displays the quick toggle button in the popover header.")
                    )
                }
            }

            Section("Shortcuts") {
                HotkeyRecorderRow(String(localized: "Cycle ANC mode"), name: .cycleAnc)
                HotkeyRecorderRow(String(localized: "Toggle conversation detection"), name: .toggleConversationDetection)
            }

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
                    Text(verbatim: "Auto").tag("system")
                    Text(verbatim: "IT").tag("it")
                    Text(verbatim: "EN").tag("en")
                    Text(verbatim: "DE").tag("de")
                    Text(verbatim: "ES").tag("es")
                    Text(verbatim: "FR").tag("fr")
                    Text(verbatim: "JA").tag("ja")
                } label: {
                    labeledRow(
                        String(localized: "Language"),
                        String(localized: "Restart the app to apply the new language.")
                    )
                }
                .pickerStyle(.segmented)

                if needsRestart {
                    HStack(spacing: 8) {
                        Image(systemName: "arrow.clockwise.circle.fill")
                            .foregroundStyle(.orange)
                        Text(String(localized: "Restart required to apply changes."))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button(String(localized: "Restart now")) {
                            relaunchPixelBudsBar()
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                    }
                    .padding(.vertical, 2)
                }
            }
        }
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
        .padding(.horizontal, 0)
        .padding(.vertical, 10)
    }

    // MARK: - About header + diagnostics

    private var appVersionString: String {
        let info = Bundle.main.infoDictionary
        let v = info?["CFBundleShortVersionString"] as? String ?? "?"
        let b = info?["CFBundleVersion"] as? String ?? "?"
        if let ts = info?["BuildTimestamp"] as? String, !ts.isEmpty {
            return "\(String(localized: "Version")) \(v) · Build \(b) · \(ts)"
        }
        return "\(String(localized: "Version")) \(v) · Build \(b)"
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
                    Text(appVersionString)
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.vertical, 4)
        }
    }

    private static func fetchSystemLogs() -> String {
        do {
            let store = try OSLogStore(scope: .currentProcessIdentifier)
            let since = Date().addingTimeInterval(-600)
            let position = store.position(date: since)
            let entries = try store.getEntries(at: position)
            let df = ISO8601DateFormatter()
            var lines: [String] = []
            for entry in entries {
                if let log = entry as? OSLogEntryLog {
                    let ts = df.string(from: log.date)
                    lines.append("\(ts) [\(log.subsystem):\(log.category)] \(log.composedMessage)")
                }
            }
            return lines.isEmpty ? "(no log entries found in the last 10 minutes)" : lines.joined(separator: "\n")
        } catch {
            return "(OSLogStore error: \(error.localizedDescription))"
        }
    }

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
        Group {
            Section {
                Text(String(localized: "These settings are stored on the earbuds firmware rather than in the app; changes sync with the device.", comment: "Firmware-backed settings note"))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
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

            Section {
                if let gc = model.snapshot?.gestureControl {
                    Picker(String(localized: "Left earbud"), selection: gestureBinding(side: \.left, current: gc.left.type.value)) {
                        Text("Digital assistant", comment: "Hold gesture option").tag(MaestroPw_RegularActionTarget.actionTargetAssistantQuery)
                        Text("Noise control", comment: "Hold gesture option").tag(MaestroPw_RegularActionTarget.actionTargetAncControl)
                    }
                    .pickerStyle(.segmented)
                    Picker(String(localized: "Right earbud"), selection: gestureBinding(side: \.right, current: gc.right.type.value)) {
                        Text("Digital assistant", comment: "Hold gesture option").tag(MaestroPw_RegularActionTarget.actionTargetAssistantQuery)
                        Text("Noise control", comment: "Hold gesture option").tag(MaestroPw_RegularActionTarget.actionTargetAncControl)
                    }
                    .pickerStyle(.segmented)
                } else {
                    placeholder(String(localized: "Loading hold gesture…", comment: "Loading placeholder"))
                }
            } header: {
                Text(String(localized: "Hold Gesture"))
            } footer: {
                Text("Long-press an earbud to trigger this action.", comment: "Hold gesture caption")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            // Temporarily disabled pending Maestro / firmware ANC cycle sync fix
            // (firmware reports incomplete/mismatched aware/adaptive loop state).
            // ANC cycle mode selection must be done from the Pixel Buds app on Android.
            #if false
            Section {
                if let loop = model.snapshot?.ancGestureLoop {
                    Toggle(String(localized: "Cancellation", comment: "ANC loop mode"), isOn: ancLoopBinding(\.active, current: loop))
                    Toggle(String(localized: (namingStyle == "apple" ? "Off (Apple)" : "Off"), comment: "ANC loop mode"), isOn: ancLoopBinding(\.off, current: loop))
                    Toggle(String(localized: "Adaptive", comment: "ANC loop mode"), isOn: ancLoopBinding(\.adaptive, current: loop))
                    if model.snapshot?.supportsAdaptiveAnc == true {
                        Toggle(String(localized: "Transparency", comment: "ANC loop mode"), isOn: ancLoopBinding(\.aware, current: loop))
                    }
                } else {
                    placeholder(String(localized: "Loading ANC cycle…", comment: "Loading placeholder"))
                }
            } header: {
                Text(String(localized: "Noise Control Cycle"))
            } footer: {
                Text("Modes the long-press cycles through when hold gesture is set to Noise control.", comment: "ANC cycle caption")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            #endif

        }
        .disabled(model.connectionState != .connected)
    }

    // MARK: - Audio tab

    private var audioTab: some View {
        Group {
            Section {
                Text(String(localized: "These settings are stored on the earbuds firmware rather than in the app; changes sync with the device.", comment: "Firmware-backed settings note"))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            EqualizerSection(model: model)
            BalanceSection(model: model)
            HearingHealthSection(model: model)
        }
    }

    // MARK: - About tab

    private var aboutTab: some View {
        Group {
            aboutHeaderSection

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

            Section("App and diagnostics") {
                infoRow(String(localized: "Version", comment: "Version row label"), appVersionString, monospaced: true)
                Button {
                    let header = diagnosticsText()
                    let activeError: String? = {
                        if let err = loginItem.lastError, !err.isEmpty { return err }
                        if case .error(let msg) = model.connectionState { return msg }
                        return nil
                    }()
                    withAnimation {
                        exportStatus = String(localized: "Diagnostics copied to clipboard.")
                    }
                    DispatchQueue.global(qos: .userInitiated).async {
                        let systemLog = Self.fetchSystemLogs()
                        var sections: [String] = [header]
                        if let activeError {
                            sections.append("=== Active Error ===\n\(activeError)")
                        }
                        sections.append("=== Process Log (last 10m, OSLogStore) ===\n\(systemLog)")
                        let body = sections.joined(separator: "\n\n") + "\n"
                        DispatchQueue.main.async {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(body, forType: .string)
                            DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
                                if exportStatus == String(localized: "Diagnostics copied to clipboard.") {
                                    withAnimation { exportStatus = nil }
                                }
                            }
                        }
                    }
                } label: {
                    Label(String(localized: "Copy diagnostics to clipboard"), systemImage: "doc.on.doc")
                }
                .buttonStyle(.bordered)
                if let exportStatus {
                    Text(exportStatus)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }
            }
        }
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

private struct EqualizerSection: View {
    @ObservedObject var model: BudsViewModel
    @State private var inProgress: MaestroPw_EqBands? = nil

    var body: some View {
        Section {
            presetPicker
            let isFlat = (effectiveBands.map {
                $0.lowBass == 0 && $0.bass == 0 && $0.mid == 0 && $0.treble == 0 && $0.upperTreble == 0
            }) ?? true
            if effectiveBands != nil && !isFlat {
                HStack {
                    Spacer()
                    Button(String(localized: "Reset to flat", comment: "EQ reset button")) {
                        var flat = MaestroPw_EqBands()
                        flat.lowBass = 0; flat.bass = 0; flat.mid = 0
                        flat.treble = 0; flat.upperTreble = 0
                        inProgress = nil
                        model.setEq(flat)
                    }
                    .controlSize(.small)
                }
            }
            volumeEqToggle
            if let bands = effectiveBands {
                EqVisual(bands: bands)
                    .listRowSeparator(.hidden)
                slider(label: String(localized: "Low bass", comment: "EQ band label"),     keyPath: \.lowBass,     current: bands.lowBass)
                slider(label: String(localized: "Bass", comment: "EQ band label"),         keyPath: \.bass,        current: bands.bass)
                slider(label: String(localized: "Mid", comment: "EQ band label"),          keyPath: \.mid,         current: bands.mid)
                slider(label: String(localized: "Treble", comment: "EQ band label"),       keyPath: \.treble,      current: bands.treble)
                slider(label: String(localized: "Upper treble", comment: "EQ band label"), keyPath: \.upperTreble, current: bands.upperTreble)
            } else {
                HStack(spacing: 6) {
                    ProgressView().controlSize(.small)
                    Text("Loading equalizer…", comment: "Loading placeholder").foregroundStyle(.secondary)
                }
            }
        } header: {
            Text("Equalizer")
        } footer: {
            Text("Each band ranges from -6 dB to +6 dB.", comment: "EQ caption")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .disabled(model.connectionState != .connected)
    }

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
                Text(LocalizedStringKey(preset.displayName)).tag(preset.id)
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
            Spacer()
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
            .labelsHidden()
            .frame(width: 170)
            Text(String(format: "%+.1f dB", current))
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
                .frame(width: 56, alignment: .trailing)
        }
    }
}

// MARK: - EQ Visual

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
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.primary.opacity(0.04))
        )
    }
}

private struct EqBarView: View {
    let label: String
    let value: Float

    private let halfPx: CGFloat = 28

    private var posH: CGFloat { value > 0 ? CGFloat( value) / 6.0 * halfPx : 0 }
    private var negH: CGFloat { value < 0 ? CGFloat(-value) / 6.0 * halfPx : 0 }

    var body: some View {
        VStack(spacing: 4) {
            VStack(spacing: 0) {
                ZStack(alignment: .bottom) {
                    Color.clear.frame(height: halfPx)
                    if posH > 0 {
                        RoundedRectangle(cornerRadius: 2, style: .continuous)
                            .fill(Color.accentColor)
                            .frame(width: 12, height: posH)
                    }
                }

                Color.secondary.opacity(0.25)
                    .frame(height: 1)

                ZStack(alignment: .top) {
                    Color.clear.frame(height: halfPx)
                    if negH > 0 {
                        RoundedRectangle(cornerRadius: 2, style: .continuous)
                            .fill(Color.accentColor.opacity(0.5))
                            .frame(width: 12, height: negH)
                    }
                }
            }
            .animation(.spring(response: 0.28, dampingFraction: 0.86), value: value)

            Text(label)
                .font(.system(size: 9.5, weight: .medium))
                .foregroundStyle(.secondary)
        }
    }
}

// MARK: - Balance

private struct BalanceSection: View {
    @ObservedObject var model: BudsViewModel
    @State private var inProgress: Int? = nil

    var body: some View {
        let hasBalance = model.snapshot?.volumeAsymmetry != nil
        let raw = model.snapshot?.volumeAsymmetry ?? 0
        let displayed = inProgress ?? Self.userValue(fromRaw: raw)

        Section {
            HStack {
                Text(verbatim: "L / R")
                    .frame(width: 110, alignment: .leading)
                Spacer()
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
                .frame(width: 170)
                Text(hasBalance ? Self.label(for: displayed) : "—")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .frame(width: 56, alignment: .trailing)
            }
        } header: {
            let isCentered = displayed == 0
            HStack {
                Text("Balance")
                Spacer()
                if hasBalance && !isCentered {
                    Button(String(localized: "Center", comment: "Balance reset button")) {
                        inProgress = nil
                        model.setVolumeAsymmetry(0)
                    }
                    .controlSize(.small)
                }
            }
        } footer: {
            Text("Adjusts the audio balance between the left and right earbuds.", comment: "Balance caption")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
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
        if value == 0 { return "0%" }
        let side = value < 0 ? String(localized: "L") : String(localized: "R")
        return "\(side) \(abs(value))%"
    }
}

// MARK: - Hearing Health Section

private struct HearingHealthSection: View {
    @ObservedObject var model: BudsViewModel

    var body: some View {
        Section {
            volumeExposureToggle
        } header: {
            Text("Hearing Health")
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
