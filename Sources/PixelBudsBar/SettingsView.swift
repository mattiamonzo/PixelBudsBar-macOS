import SwiftUI
import KeyboardShortcuts
import MaestroIOBluetooth

private enum SettingsTab: String, CaseIterable, Identifiable {
    case general, controls, audio, about
    var id: String { rawValue }
    var title: LocalizedStringKey {
        switch self {
        case .general:  "General"
        case .controls: "Controls"
        case .audio:    "Audio"
        case .about:    "About"
        }
    }
    var icon: String {
        switch self {
        case .general:  "gearshape.fill"
        case .controls: "hand.tap.fill"
        case .audio:    "waveform"
        case .about:    "info.circle.fill"
        }
    }
    var color: Color {
        switch self {
        case .general:  .gray
        case .controls: .orange
        case .audio:    .pink
        case .about:    .blue
        }
    }
    var subtitle: LocalizedStringKey {
        switch self {
        case .general:  "Manage startup behavior, notifications, menu bar appearance, and shortcuts."
        case .controls: "Configure earbud gestures, multipoint, and automatic detection features."
        case .audio:    "Fine-tune the equalizer, left/right balance, and hearing health settings."
        case .about:    "View app version, earbud firmware, serial numbers, and diagnostics."
        }
    }
}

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
    @AppStorage("namingStyle") private var namingStyle = "google"

    @State private var selectedTab: SettingsTab? = .general
    @State private var language: String = SettingsView.currentLanguageCode()
    @ObservedObject private var updater = UpdaterController.shared
    @State private var needsRestart = false
    @State private var exportStatus: String? = nil

    var body: some View {
        let tab = selectedTab ?? .general
        NavigationSplitView {
            List(SettingsTab.allCases, selection: $selectedTab) { item in
                Label {
                    Text(item.title)
                } icon: {
                    Image(systemName: item.icon)
                        .foregroundStyle(.white)
                        .frame(width: 22, height: 22)
                        .background(item.color.gradient, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                }
                .tag(item)
            }
            .listStyle(.sidebar)
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: 0) {
                    Divider().opacity(0.4)
                    Button(role: .destructive) {
                        NSApp.terminate(nil)
                    } label: {
                        Label("Quit Pixel Buds Bar", systemImage: "power")
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                }
            }
            .navigationSplitViewColumnWidth(min: 200, ideal: 215, max: 240)
        } detail: {
            Form {
                Section {
                    VStack(spacing: 10) {
                        Image(systemName: tab.icon)
                            .font(.system(size: 28, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 56, height: 56)
                            .background(tab.color.gradient, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            
                        Text(tab.title)
                            .font(.title2.weight(.bold))
                        Text(tab.subtitle)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: 420)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                }
                if model.connectionState != .connected { statusBanner }
                if let err = model.lastWriteError {
                    Section {
                        LabeledContent {
                            Button("Dismiss") { model.clearWriteError() }.buttonStyle(.borderless)
                        } label: {
                            Label(err, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                        }
                    }
                }
                if model.snapshot?.bothInCase == true && (tab == .controls || tab == .audio) {
                    Section {
                        Label("Buds are in the case. Take one out and wear it to change settings.", systemImage: "info.circle")
                            .foregroundStyle(.secondary)
                    }
                }
                switch tab {
                case .general:  generalForm
                case .controls: controlsForm
                case .audio:    audioForm
                case .about:    aboutForm
                }
            }
            .formStyle(.grouped)
            .navigationTitle(Text(verbatim: "Pixel Buds Bar"))
        }
        .navigationSplitViewStyle(.balanced)
        .toolbar(removing: .sidebarToggle)
        .frame(minWidth: 720, idealWidth: 760, minHeight: 560, idealHeight: 720)
        .onAppear {
            applyTheme()
            Task { @MainActor in loginItem.refresh() }
        }
        .onChange(of: popoverTheme) { _, _ in applyTheme() }
    }

    @ViewBuilder private var generalForm: some View {
        Section("Updates") {
            Button {
                updater.checkForUpdates()
            } label: {
                Label("Check for Updates…", systemImage: "arrow.triangle.2.circlepath")
            }
            .disabled(!updater.canCheckForUpdates)
        }

        Section("Startup and behavior") {
            Toggle(isOn: Binding(
                get: { loginItem.state == .enabled || loginItem.state == .requiresApproval },
                set: { loginItem.setEnabled($0) }
            )) {
                Text("Launch at login")
            }
            if loginItem.state == .requiresApproval {
                LabeledContent("Approval required in System Settings.") {
                    Button("Open Login Items") { loginItem.openLoginItemsSettings() }
                }
            }
            if let loginError = loginItem.lastError {
                Text(loginError).font(.caption).foregroundStyle(.orange)
            }
            Toggle("Open popover at launch", isOn: $autoOpenOnLaunch)
            Picker("Language", selection: languageBinding) {
                Text("System").tag("system")
                Divider()
                Text(verbatim: "Italiano").tag("it")
                Text(verbatim: "English").tag("en")
                Text(verbatim: "Deutsch").tag("de")
                Text(verbatim: "Español").tag("es")
                Text(verbatim: "Français").tag("fr")
                Text(verbatim: "日本語").tag("ja")
            }
            if needsRestart {
                LabeledContent("Restart required to apply changes.") {
                    Button("Restart now") { relaunchPixelBudsBar() }.buttonStyle(.borderedProminent)
                }
            }
        }

        Section("Battery and notifications") {
            VStack(alignment: .leading, spacing: 2) {
                Toggle("Background battery monitoring", isOn: Binding(
                    get: { model.backgroundMonitoringEnabled },
                    set: { model.setBackgroundMonitoring($0) }
                ))
                Text("Keeps the Bluetooth link active when the popover is closed so low battery notifications can fire.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Toggle("Low battery notifications", isOn: $lowBatteryNotificationsEnabled)
            let sortedThresholds = LowBatteryNotifier.thresholdOptions.sorted()
            if sortedThresholds.count <= 3 {
                Picker("Notification threshold", selection: $lowBatteryThreshold) {
                    ForEach(sortedThresholds, id: \.self) { Text("\($0)%").tag($0) }
                }
                .pickerStyle(.segmented)
                .disabled(!lowBatteryNotificationsEnabled)
            } else {
                Picker("Notification threshold", selection: $lowBatteryThreshold) {
                    ForEach(sortedThresholds, id: \.self) { Text("\($0)%").tag($0) }
                }
                .pickerStyle(.menu)
                .disabled(!lowBatteryNotificationsEnabled)
            }
        }

        Section("Menu bar") {
            Toggle("Battery percentage in menu bar", isOn: $showPercentInMenuBar)
            Toggle("Include case in menu bar", isOn: $showCaseInMenuBar).disabled(!showPercentInMenuBar)
        }

        Section("Appearance") {
            Picker("Theme", selection: $popoverTheme) {
                Text("System").tag("system")
                Text("Light").tag("light")
                Text("Dark").tag("dark")
            }.pickerStyle(.segmented)
            Picker("Popover style", selection: $namingStyle) {
                Text(verbatim: "Original").tag("apple")
                Text(verbatim: "Apple").tag("apple2")
                Text(verbatim: "Google").tag("google")
            }.pickerStyle(.segmented)
            Toggle("Show conversation detection in popover", isOn: $showConversationDetectionButton)
        }

        Section("Shortcuts") {
            HotkeyRecorderRow(String(localized: "Cycle ANC mode"), name: .cycleAnc)
            HotkeyRecorderRow(String(localized: "Toggle conversation detection"), name: .toggleConversationDetection)
        }
    }

    @ViewBuilder private var controlsForm: some View {
        Section {
            Toggle("Conversation detection", isOn: Binding(get: { model.snapshot?.conversationDetection ?? false }, set: { model.setConversationDetection($0) }))
                .disabled(model.snapshot?.conversationDetection == nil)
            Toggle("In-ear detection", isOn: Binding(get: { model.snapshot?.onHeadDetection ?? false }, set: { model.setOnHeadDetection($0) }))
                .disabled(model.snapshot?.onHeadDetection == nil)
            Toggle("Multipoint", isOn: Binding(get: { model.snapshot?.multipoint ?? false }, set: { model.setMultipoint($0) }))
                .disabled(model.snapshot?.multipoint == nil)
            Toggle("Touch controls", isOn: Binding(get: { model.snapshot?.touchControls ?? false }, set: { model.setTouchControls($0) }))
                .disabled(model.snapshot?.touchControls == nil)
        } header: { Text("Controls") }
        .disabled(model.connectionState != .connected)

        Section("Hold Gesture") {
            if let gc = model.snapshot?.gestureControl {
                Picker("Left earbud", selection: gestureBinding(\.left, gc.left.type.value)) {
                    Text("Digital assistant").tag(MaestroPw_RegularActionTarget.actionTargetAssistantQuery)
                    Text("Noise control").tag(MaestroPw_RegularActionTarget.actionTargetAncControl)
                }
                .pickerStyle(.segmented)
                Picker("Right earbud", selection: gestureBinding(\.right, gc.right.type.value)) {
                    Text("Digital assistant").tag(MaestroPw_RegularActionTarget.actionTargetAssistantQuery)
                    Text("Noise control").tag(MaestroPw_RegularActionTarget.actionTargetAncControl)
                }
                .pickerStyle(.segmented)
            } else {
                ProgressView().controlSize(.small)
            }
        }
        .disabled(model.connectionState != .connected)
    }

    @ViewBuilder private var audioForm: some View {
        EqualizerSection(model: model)
        BalanceSection(model: model)
        Section("Hearing Health") {
            Toggle("Mono audio", isOn: Binding(get: { model.snapshot?.monoAudio ?? false }, set: { model.setMonoAudio($0) }))
                .disabled(model.snapshot?.monoAudio == nil)
            Toggle("Loud volume warnings", isOn: Binding(get: { model.snapshot?.volumeExposureNotifications ?? false }, set: { model.setVolumeExposureNotifications($0) }))
                .disabled(model.snapshot?.volumeExposureNotifications == nil)
        }
        .disabled(model.connectionState != .connected)
    }

    @ViewBuilder private var aboutForm: some View {
        Section {
            HStack(spacing: 12) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 48, height: 48)
                VStack(alignment: .leading) {
                    Text(verbatim: "Pixel Buds Bar").font(.headline)
                    Text(appVersionString).font(.subheadline).foregroundStyle(.secondary)
                }
            }
        }
        if let info = model.snapshot?.deviceInfo {
            Section("Firmware") {
                LabeledContent("Left", value: info.firmwareLeft)
                LabeledContent("Right", value: info.firmwareRight)
                if !info.firmwareCase.isEmpty { LabeledContent("Case", value: info.firmwareCase) }
            }
            Section("Serials") {
                LabeledContent("Left") { Text(info.serialLeft).font(.body.monospaced()).textSelection(.enabled) }
                LabeledContent("Right") { Text(info.serialRight).font(.body.monospaced()).textSelection(.enabled) }
                if !info.serialCase.isEmpty {
                    LabeledContent("Case") { Text(info.serialCase).font(.body.monospaced()).textSelection(.enabled) }
                }
            }
        }
        Section("Diagnostics") {
            LabeledContent("Version", value: appVersionString)
            Button("Copy diagnostics to clipboard") {
                var lines = [
                    "Pixel Buds Bar \(appVersionString)",
                    "Connection: \(model.connectionState)",
                ]
                if let snap = model.snapshot {
                    if !snap.deviceName.isEmpty { lines.append("Device: \(snap.deviceName)") }
                    if let info = snap.deviceInfo {
                        if !info.firmwareLeft.isEmpty { lines.append("FW Left: \(info.firmwareLeft)") }
                        if !info.firmwareRight.isEmpty { lines.append("FW Right: \(info.firmwareRight)") }
                        if !info.firmwareCase.isEmpty { lines.append("FW Case: \(info.firmwareCase)") }
                    }
                }
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(lines.joined(separator: "\n") + "\n", forType: .string)
                exportStatus = String(localized: "Diagnostics copied to clipboard.")
            }
            if let exportStatus { Text(exportStatus).font(.caption).foregroundStyle(.secondary) }
        }
    }

    private var statusBanner: some View {
        Section {
            if case .connecting = model.connectionState {
                HStack(spacing: 8) { ProgressView().controlSize(.small); Text("Connecting…").foregroundStyle(.secondary) }
            } else if case .error(let msg) = model.connectionState {
                Label(msg, systemImage: "exclamationmark.triangle").foregroundStyle(.orange)
            } else {
                Label("Not connected", systemImage: "circle.dotted").foregroundStyle(.secondary)
            }
        }
    }

    private func applyTheme() {
        let appearance: NSAppearance? = {
            switch popoverTheme {
            case "light": return NSAppearance(named: .aqua)
            case "dark":  return NSAppearance(named: .darkAqua)
            default:      return nil
            }
        }()
        for window in NSApp.windows where !NSStringFromClass(type(of: window)).contains("StatusBarWindow") {
            window.appearance = appearance
        }
    }

    private var appVersionString: String {
        let info = Bundle.main.infoDictionary
        return "\(String(localized: "Version")) \(info?["CFBundleShortVersionString"] as? String ?? "?") · Build \(info?["CFBundleVersion"] as? String ?? "?")"
    }
    private static let languageCodes = ["it", "en", "de", "es", "fr", "ja"]
    private static func currentLanguageCode() -> String {
        if let first = UserDefaults.standard.stringArray(forKey: "AppleLanguages")?.first,
           languageCodes.contains(first) { return first }
        return "system"
    }
    private var languageBinding: Binding<String> {
        Binding(get: { language }, set: { v in
            guard v != language else { return }
            language = v
            if v == "system" { UserDefaults.standard.removeObject(forKey: "AppleLanguages") }
            else { UserDefaults.standard.set([v], forKey: "AppleLanguages") }
            UserDefaults.standard.synchronize()
            needsRestart = true
        })
    }
    private func gestureBinding(_ side: WritableKeyPath<MaestroPw_GestureControl, MaestroPw_DeviceGestureControl>, _ current: MaestroPw_RegularActionTarget) -> Binding<MaestroPw_RegularActionTarget> {
        Binding(get: { current }, set: { v in
            guard var gc = model.snapshot?.gestureControl else { return }
            gc[keyPath: side].type.value = v
            model.setGestureControl(gc)
        })
    }
}

private struct EqualizerSection: View {
    @ObservedObject var model: BudsViewModel
    @State private var inProgress: MaestroPw_EqBands? = nil
    private var bands: MaestroPw_EqBands? { inProgress ?? model.snapshot?.eq }

    var body: some View {
        let isFlat = (bands.map { $0.lowBass == 0 && $0.bass == 0 && $0.mid == 0 && $0.treble == 0 && $0.upperTreble == 0 }) ?? true
        Section("Equalizer") {
            Picker("Preset", selection: Binding<String>(
                get: { inProgress != nil ? "custom" : (model.snapshot?.eqPreset?.id ?? "custom") },
                set: { id in inProgress = nil; if let p = EqPreset.all.first(where: { $0.id == id }) { model.setEqPreset(p) } }
            )) {
                ForEach(EqPreset.all) { Text(LocalizedStringKey($0.displayName)).tag($0.id) }
                Divider()
                Text("Custom").tag("custom")
            }
            if bands != nil && !isFlat {
                Button("Reset to flat") { inProgress = nil; model.setEq(MaestroPw_EqBands()) }
            }
            Toggle("Volume EQ", isOn: Binding(get: { model.snapshot?.volumeEqEnabled ?? false }, set: { model.setVolumeEqEnabled($0) }))
                .disabled(model.snapshot?.volumeEqEnabled == nil)
            if let b = bands {
                eqSlider("Low bass", \.lowBass, b.lowBass)
                eqSlider("Bass", \.bass, b.bass)
                eqSlider("Mid", \.mid, b.mid)
                eqSlider("Treble", \.treble, b.treble)
                eqSlider("Upper treble", \.upperTreble, b.upperTreble)
            }
        }
        .disabled(model.connectionState != .connected)
    }

    private func eqSlider(_ title: LocalizedStringKey, _ kp: WritableKeyPath<MaestroPw_EqBands, Float>, _ current: Float) -> some View {
        LabeledContent(title) {
            HStack(spacing: 10) {
                Slider(value: Binding(get: { Double(bands?[keyPath: kp] ?? 0) }, set: { v in
                    var b = bands ?? MaestroPw_EqBands(); b[keyPath: kp] = Float(v); inProgress = b
                }), in: -6...6, onEditingChanged: { editing in
                    guard !editing, let b = inProgress else { return }
                    model.setEq(b)
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { if inProgress == b { inProgress = nil } }
                })
                .labelsHidden().frame(width: 200)
                Text(String(format: "%+.1f dB", current)).font(.caption.monospacedDigit()).foregroundStyle(.secondary).frame(width: 52, alignment: .trailing)
            }
        }
    }
}

private struct BalanceSection: View {
    @ObservedObject var model: BudsViewModel
    @State private var inProgress: Int? = nil

    var body: some View {
        let hasBalance = model.snapshot?.volumeAsymmetry != nil
        let raw = model.snapshot?.volumeAsymmetry ?? 0
        let displayed = inProgress ?? { let r = Int(raw); return (r % 2 == 1) ? (r / 2) : -(r / 2) }()
        Section("Balance") {
            LabeledContent("Balance") {
                VStack(spacing: 4) {
                    Slider(value: Binding(get: { Double(displayed) }, set: { v in
                        let r = Int(v.rounded()); inProgress = abs(r) <= 3 ? 0 : r
                    }), in: -100...100, onEditingChanged: { editing in
                        guard !editing, let v = inProgress else { return }
                        let c = min(max(v, -100), 99)
                        model.setVolumeAsymmetry(Int32(abs(c) * 2 + (c > 0 ? 1 : 0)))
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { if inProgress == v { inProgress = nil } }
                    })
                    .labelsHidden().frame(width: 260)
                    HStack { Text("Left"); Spacer(); Text("Right") }
                        .font(.caption).foregroundStyle(.secondary).frame(width: 260)
                }
            }
        }
        .disabled(model.connectionState != .connected || !hasBalance)
    }
}
