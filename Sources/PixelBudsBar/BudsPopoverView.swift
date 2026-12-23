import SwiftUI
import MaestroIOBluetooth

private final class SpinBox: ObservableObject {
    @Published var angle: Double = 0
}

struct BudsPopoverView: View {
    @AppStorage("showConversationDetectionButton") private var showConversationDetectionButton = true
    @AppStorage("monochromeStyle") private var monochromeStyle = false
    @ObservedObject var model: BudsViewModel
    @AppStorage("namingStyle") private var namingStyle = "google"
    @Namespace private var ancNamespace
    @StateObject private var spin = SpinBox()

    @AppStorage(AppDelegate.popoverThemeKey) private var popoverTheme = "system"
    @Environment(\.colorScheme) private var systemColorScheme

    private var colorScheme: ColorScheme {
        switch popoverTheme {
        case "light": return .light
        case "dark":  return .dark
        default:      return systemColorScheme
        }
    }

    private var isErrorState: Bool {
        if case .error = model.connectionState { return true }
        return false
    }

    private var targetWidth: CGFloat? {
        (model.snapshot != nil || isErrorState) ? (contentWidth + outerPadding * 2) : nil
    }

    private var layoutSignature: String {
        "\(model.snapshot != nil)-\(model.showsLiveData)-\(model.snapshot?.bothInCase ?? true)-\(model.lastWriteError != nil)-\(isErrorState)"
    }

    private let contentWidth: CGFloat = 312
    private let outerPadding: CGFloat = 14

    private func disconnectedStatusText(at now: Date) -> String {
        if model.snapshotExpired {
            return String(localized: "Not connected for more than 4 h", comment: "Disconnected for over 4 hours")
        }
        // Se non ci sono dati batteria da mostrare (snapshot == nil), solo "Non connesso".
        guard let snap = model.snapshot else {
            return String(localized: "Not connected", comment: "Connection state label")
        }
        let since = snap.staleSince ?? snap.updatedAt
        let elapsed = Int(now.timeIntervalSince(since))
        if elapsed < 60 {
            return String(localized: "Not connected", comment: "Connection state label")
        }
        if elapsed >= 4 * 3600 {
            return String(localized: "Not connected for more than 4 h", comment: "Disconnected for over 4 hours")
        }
        if elapsed < 3600 {
            let mins = elapsed / 60
            return String(format: String(localized: "Not connected for %d min", comment: "Disconnected duration in minutes"), mins)
        }
        let hours = elapsed / 3600
        return String(format: String(localized: "Not connected for %d h", comment: "Disconnected duration in hours"), hours)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header

            if let snap = model.snapshot {
                let live = model.showsLiveData
                if !live && model.connectionState != .notConnected && model.connectionState != .connecting {
                    notLiveNotice(since: snap.updatedAt)
                }
                batteryRows(snap, live: live)
                if live && !snap.bothInCase {
                    ancControl(snap)
                }
            } else if case .error(let message) = model.connectionState {
                errorView(message)
            }

            if let writeError = model.lastWriteError {
                writeErrorBanner(writeError)
            }
        }
        .padding(outerPadding)
        .frame(minWidth: targetWidth == nil ? 228 : targetWidth, maxWidth: targetWidth)
        .animation(
            .interactiveSpring(response: 0.44, dampingFraction: 0.76, blendDuration: 0.18),
            value: layoutSignature
        )
        .environment(\.colorScheme, colorScheme)
        .modifier(LiquidGlassModifier())
        .onAppear {
            Task { @MainActor in
                model.clearSnapshotIfExpired()
                model.acquireConnection()
            }
        }
        .onDisappear { Task { @MainActor in model.releaseConnection() } }
    }

    private func notLiveNotice(since: Date) -> some View {
        let isError: Bool = { if case .error = model.connectionState { return true } else { return false } }()
        let title: String
        if model.linkStuck {
            title = String(localized: "The Mac's Bluetooth channel to the buds is stuck", comment: "Notice when the system RFCOMM channel is wedged")
        } else if isError {
            title = String(localized: "Can't reach the buds' controls", comment: "Notice when the control channel can't be opened")
        } else if model.connectionState == .notConnected {
            title = String(localized: "Not connected to this Mac", comment: "Notice when there is no live connection to the buds")
        } else {
            title = String(localized: "Connecting…", comment: "Notice while reconnecting")
        }
        return HStack(alignment: .top, spacing: 6) {
            Image(systemName: isError ? "exclamationmark.triangle.fill" : "antenna.radiowaves.left.and.right.slash")
                .foregroundStyle(isError ? AnyShapeStyle(.orange) : AnyShapeStyle(.secondary))
                .imageScale(.small)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.caption)
                    .fixedSize(horizontal: false, vertical: true)
                if model.linkStuck {
                    Text("Audio is fine, but battery and settings can't update. Resetting the link fixes it; sound drops for a few seconds.",
                         comment: "Explains the stuck-channel state and the reset")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Button(String(localized: "Reset Bluetooth link", comment: "Button that drops and restores the Bluetooth link")) {
                        model.resetBluetoothLink()
                    }
                    .controlSize(.small)
                    .padding(.top, 2)
                } else if isError {
                    Button(String(localized: "Reconnect", comment: "Reconnect button")) {
                        model.forceReconnect()
                    }
                    .controlSize(.small)
                    .padding(.top, 2)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(8)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(.quaternary.opacity(0.5)))
    }

    private func writeErrorBanner(_ message: String) -> some View {
        HStack(alignment: .top, spacing: 6) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
                .imageScale(.small)
            Text(message)
                .font(.caption)
                .foregroundStyle(.orange)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Button {
                model.clearWriteError()
            } label: {
                Image(systemName: "xmark")
                    .imageScale(.small)
            }
            .buttonStyle(.borderless)
        }
        .padding(8)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(.orange.opacity(0.1)))
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text(model.snapshot?.deviceName ?? "PixelBudsBar")
                    .font(.system(size: 15, weight: .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .truncationMode(.tail)

                statusIndicator
                    .font(.system(size: 11))
                    .layoutPriority(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Spacer(minLength: targetWidth == nil ? 16 : 4)

            HStack(spacing: 8) {
                let isConnected = model.showsLiveData || model.connectionState == .connected
                if showConversationDetectionButton && isConnected {
                    let convOn = model.snapshot?.conversationDetection ?? false
                    headerCircleButton(
                        systemName: "person.wave.2",
                        help: String(localized: "Conversation detection"),
                        rotation: 0,
                        tint: !isConnected ? Color.secondary.opacity(0.45) : (convOn ? (monochromeStyle ? .primary : .accentColor) : .primary),
                        isActive: isConnected && convOn,
                        showSlash: isConnected && !convOn,
                        isEnabled: isConnected
                    ) {
                        model.setConversationDetection(!convOn)
                    }
                }

                headerCircleButton(
                    systemName: "arrow.clockwise",
                    help: String(localized: "Reconnect"),
                    rotation: spin.angle
                ) {
                    withAnimation(.easeInOut(duration: 0.6)) {
                        spin.angle += 360
                    }
                    model.forceReconnect()
                }

                headerCircleButton(
                    systemName: "gearshape",
                    help: String(localized: "Settings…"),
                    rotation: 0
                ) {
                    (NSApp.delegate as? AppDelegate)?.openSettings()
                }
            }
        }
        .padding(.horizontal, 2)
        .frame(maxWidth: targetWidth == nil ? nil : .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func headerCircleButton(
        systemName: String,
        help: String,
        rotation: Double,
        tint: Color = .secondary,
        isActive: Bool = false,
        showSlash: Bool = false,
        isEnabled: Bool = true,
        action: @escaping () -> Void
    ) -> some View {
        let icon = ZStack {
            Image(systemName: systemName)
                .symbolRenderingMode(.hierarchical)
                .font(.system(size: 12.5, weight: .medium))
                .rotationEffect(.degrees(rotation))
                .mask {
                    ZStack {
                        Color.white
                        if showSlash {
                            Capsule()
                                .frame(width: 20, height: 3.8)
                                .rotationEffect(.degrees(-45))
                                .blendMode(.destinationOut)
                        }
                    }
                    .compositingGroup()
                }
            if showSlash {
                Capsule()
                    .frame(width: 18, height: 1.8)
                    .rotationEffect(.degrees(-45))
            }
        }
        .foregroundStyle(isActive ? Color.accentColor : tint)

        let base = Button(action: action) {
            icon
                .frame(width: 30, height: 30)
                .background {
                    if isActive {
                        Circle().fill(Color.white)
                    }
                }
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1 : 0.45)
        .help(help)

        if isActive {
            base
        } else if #available(macOS 26.0, *) {
            base.glassEffect(.clear, in: Circle())
        } else {
            base.background(.ultraThinMaterial, in: Circle())
        }
    }

    private var statusIndicator: some View {
        Group {
            switch model.showsLiveData ? .connected : model.connectionState {
            case .idle:
                Text("Idle", comment: "Connection state label in popover header").foregroundStyle(.secondary)
            case .connecting:
                HStack(spacing: 4) {
                    ProgressView().controlSize(.small)
                    Text("Connecting…", comment: "Connection state label").foregroundStyle(.secondary)
                }
            case .connected:
                HStack(spacing: 4) {
                    Circle().fill(.green).frame(width: 6, height: 6)
                    Text(namingStyle == "apple" ? String(localized: "Connected", comment: "Connection state label") : String(localized: "Active", comment: "Connection state label"))
                .contentTransition(.opacity)
                .animation(.easeInOut(duration: 0.2), value: namingStyle)
                .foregroundStyle(.secondary)
                    if let codec = model.snapshot?.activeCodec {
                        Text("· \(codec)")
                            .foregroundStyle(.tertiary)
                    }
                }
            case .notConnected:
                HStack(spacing: 4) {
                    Circle().fill(.secondary).frame(width: 6, height: 6)
                    Text(disconnectedStatusText(at: Date()))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }
            case .error:
                HStack(spacing: 4) {
                    Circle().fill(.red).frame(width: 6, height: 6)
                    Text("Error", comment: "Connection error label").foregroundStyle(.secondary)
                }
            }
        }
        .font(.caption)
    }

    private func errorView(_ message: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Couldn't connect", systemImage: "exclamationmark.triangle")
                .font(.subheadline)
                .foregroundStyle(.orange)
            Text(message)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if model.linkStuck {
                Button(String(localized: "Reset Bluetooth link", comment: "Button that drops and restores the Bluetooth link")) {
                    model.resetBluetoothLink()
                }
                .controlSize(.small)
            } else {
                Button {
                    model.forceReconnect()
                } label: {
                    Label(String(localized: "Reconnect", comment: "Reconnect button"),
                          systemImage: "arrow.clockwise")
                }
                .controlSize(.small)
            }
        }
    }

    private func batteryRows(_ snap: BudsViewModel.BudsSnapshot, live: Bool) -> some View {
        let anyBolt = snap.leftCharging || snap.rightCharging || snap.caseCharging || snap.leftInCase || snap.rightInCase
        return VStack(spacing: 8) {
            BatteryRow(
                iconName: "left_bud",
                label: String(localized: "Left", comment: "Earbud side label"),
                percent: Int(snap.leftBattery),
                charging: snap.leftCharging,
                placement: snap.leftInCase ? String(localized: "in case", comment: "Earbud placement label") : nil,
                stale: snap.leftStale || !live,
                disconnected: !live,
                showBoltColumn: anyBolt
            )
            BatteryRow(
                iconName: "right_bud",
                label: String(localized: "Right", comment: "Earbud side label"),
                percent: Int(snap.rightBattery),
                charging: snap.rightCharging,
                placement: snap.rightInCase ? String(localized: "in case", comment: "Earbud placement label") : nil,
                stale: snap.rightStale || !live,
                disconnected: !live,
                showBoltColumn: anyBolt
            )

            let defaults = UserDefaults.standard
            let caseKey = "lastKnownCaseBattery"
            let timeKey = "lastKnownCaseTime"
            let maxAge: TimeInterval = 4 * 3600

            if snap.caseChargingKnown && snap.caseBattery > 0 {
                BatteryRow(
                    iconName: (live && ((snap.leftInCase && !snap.leftStale) || (snap.rightInCase && !snap.rightStale))) ? "case_open" : "case_closed",
                    label: String(localized: "Case", comment: "Battery case label"),
                    percent: Int(snap.caseBattery),
                    charging: snap.caseCharging,
                    placement: nil,
                    stale: snap.caseStale || !live,
                    isCase: true,
                    disconnected: !live,
                showBoltColumn: anyBolt
            )
            } else {
                let savedPct = defaults.integer(forKey: caseKey)
                let savedTime = defaults.double(forKey: timeKey)
                let isFresh = savedTime > 0 && (Date().timeIntervalSince1970 - savedTime) < maxAge
                if savedPct > 0 && isFresh {
                    BatteryRow(
                        iconName: "case_closed",
                        label: String(localized: "Case", comment: "Battery case label"),
                        percent: savedPct,
                        charging: false,
                        placement: nil,
                        stale: true,
                        isCase: true,
                        disconnected: !live,
                showBoltColumn: anyBolt
            )
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity)
        .background(
            .ultraThinMaterial,
            in: RoundedRectangle(cornerRadius: 17, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 17, style: .continuous)
                .strokeBorder(
                    Color.primary.opacity(colorScheme == .dark ? 0.10 : 0.07),
                    lineWidth: 0.6
                )
        }
    }

    private func ancControl(_ snap: BudsViewModel.BudsSnapshot) -> some View {
        let modes: [(MaestroPw_AncState, LocalizedStringKey, String, Color)] = {
            var list: [(MaestroPw_AncState, LocalizedStringKey, String, Color)] = [
                (.active, "ANC", "waveform.circle.fill", .blue),
                (.off, namingStyle == "apple" ? LocalizedStringKey("Off (Apple)") : LocalizedStringKey("Off"), "circle.slash", .gray.opacity(0.75)),
            ]
            if snap.supportsAdaptiveAnc {
                list.append((.adaptive, "Adaptive", "sparkles", .purple))
            }
            list.append((.aware, "Transparency", "ear", .green))
            return list
        }()

        let activeColor = monochromeStyle ? Color.accentColor : (modes.first(where: { $0.0 == snap.anc })?.3 ?? .blue)
        let pillShape = RoundedRectangle(cornerRadius: 13, style: .continuous)

        return VStack(alignment: .leading, spacing: 6) {
            Text(namingStyle == "apple" ? String(localized: "Noise Control", comment: "ANC section header (Apple style)") : String(localized: "Active Noise Control", comment: "ANC section header (Google style)"))
                .contentTransition(.opacity)
                .animation(.easeInOut(duration: 0.2), value: namingStyle)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.primary.opacity(0.85))
                .padding(.horizontal, 2)

            ZStack {
                HStack(spacing: 4) {
                    ForEach(modes, id: \.0) { mode, _, _, _ in
                        ZStack {
                            if snap.anc == mode {
                                pillShape
                                    .fill(
                                        LinearGradient(
                                            colors: [activeColor.opacity(0.92), activeColor.opacity(0.74)],
                                            startPoint: .top,
                                            endPoint: .bottom
                                        )
                                    )
                                    .overlay(
                                        pillShape.strokeBorder(Color.white.opacity(0.38), lineWidth: 0.7)
                                    )
                                    .shadow(color: activeColor.opacity(0.28), radius: 5, y: 1.5)
                                    .matchedGeometryEffect(id: "ancGlideBubble", in: ancNamespace)
                            } else {
                                Color.clear
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .frame(height: 46)
                    }
                }

                HStack(spacing: 4) {
                    ForEach(modes, id: \.0) { mode, label, symbol, _ in
                        let isSelected = snap.anc == mode
                        Button {
                            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                            ancBinding(snap).wrappedValue = mode
                        } label: {
                            VStack(spacing: 2) {
                                Image(systemName: symbol)
                                    .font(.system(size: 14, weight: .medium))
                                    .frame(height: 18)
                                Text(label)
                                    .font(.system(size: 10, weight: .medium))
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.75)
                            }
                            .frame(maxWidth: .infinity)
                            .frame(height: 46)
                            .foregroundStyle(isSelected ? Color.white : (colorScheme == .dark ? Color.secondary : Color.primary.opacity(0.78)))
                            .scaleEffect(isSelected ? 1.03 : 1.0)
                            .contentShape(pillShape)
                        }
                        .buttonStyle(.plain)
                        .disabled(snap.bothInCase)
                    }
                }
            }
            .animation(.spring(response: 0.28, dampingFraction: 0.86), value: snap.anc)
            .padding(4)
            .frame(maxWidth: .infinity)
            .background(
                .ultraThinMaterial,
                in: RoundedRectangle(cornerRadius: 17, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 17, style: .continuous)
                    .strokeBorder(
                        Color.primary.opacity(colorScheme == .dark ? 0.12 : 0.08),
                        lineWidth: 0.6
                    )
            }
            .opacity(snap.bothInCase ? 0.5 : 1.0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func ancBinding(_ snap: BudsViewModel.BudsSnapshot) -> Binding<MaestroPw_AncState> {
        Binding(
            get: { snap.anc },
            set: { model.setAnc($0) }
        )
    }
}

private struct BatteryRow: View {
    let iconName: String
    let label: String
    let percent: Int
    let charging: Bool
    let placement: String?
    var stale = false
    var isCase = false
    var disconnected = false
    var showBoltColumn = false

    private var isDimmed: Bool {
        disconnected || (stale && !isCase)
    }

    var body: some View {
        HStack(alignment: .center, spacing: 8) {
            BudsIconView(resourceName: iconName, fallbackSymbol: "earbuds", size: 22)
                .frame(width: 24, height: 24, alignment: .center)
                .opacity(isDimmed ? 0.45 : 1)

            VStack(alignment: .leading, spacing: 1) {
                Text(label)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(isDimmed ? Color.secondary : Color.primary)
                    .lineLimit(1)
                if let placement {
                    Text(placement)
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .frame(width: 78, alignment: .leading)

            HStack(spacing: 4) {
                if showBoltColumn {
                    Group {
                        if charging || (placement != nil && !isCase) {
                            Image(systemName: "bolt.fill")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(.green)
                        } else {
                            Color.clear
                        }
                    }
                    .frame(width: 14, height: 14, alignment: .center)
                    .transition(.opacity.combined(with: .scale(scale: 0.75)))
                }

                Text("\(percent)%")
                    .font(.system(size: 13, weight: .medium).monospacedDigit())
                    .foregroundStyle(isDimmed ? Color.secondary : Color.primary)
                    .lineLimit(1)
                    .frame(width: 42, alignment: .trailing)
            }
            .fixedSize(horizontal: true, vertical: false)

            BatteryBar(percent: percent, charging: charging)
                .frame(minWidth: 56, maxWidth: .infinity, minHeight: 6, maxHeight: 6)
                .opacity(isDimmed ? 0.45 : 1)
        }
        .animation(.spring(response: 0.28, dampingFraction: 0.86), value: showBoltColumn)
        .frame(maxWidth: .infinity, minHeight: 28, alignment: .leading)
    }
}

private struct BatteryBar: View {
    let percent: Int
    let charging: Bool

    private var fraction: CGFloat {
        CGFloat(max(0, min(100, percent))) / 100.0
    }

    private var baseColor: Color {
        if charging { return .green }
        if percent <= 20 { return .red }
        if percent <= 50 { return Color(red: 0.98, green: 0.74, blue: 0.02) }
        return .green
    }

    var body: some View {
        GeometryReader { geo in
            let fillWidth = max(geo.size.height, geo.size.width * fraction)
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.primary.opacity(0.14))
                    .overlay(
                        Capsule()
                            .strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.5)
                    )
                if percent > 0 {
                    Capsule()
                        .fill(
                            LinearGradient(
                                colors: [baseColor.opacity(0.90), baseColor.opacity(0.78)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .overlay(
                            Capsule()
                                .fill(
                                    LinearGradient(
                                        colors: [.white.opacity(0.24), .white.opacity(0.03), .clear],
                                        startPoint: .top,
                                        endPoint: .center
                                    )
                                )
                        )
                        .shadow(color: baseColor.opacity(0.20), radius: 2, y: 1)
                        .frame(width: fillWidth)
                        .animation(.spring(response: 0.45, dampingFraction: 0.78), value: percent)
                }
            }
        }
        .frame(height: 7)
    }
}

private struct LiquidGlassModifier: ViewModifier {
    @AppStorage(AppDelegate.popoverThemeKey) private var popoverTheme = "system"
    @Environment(\.colorScheme) private var systemColorScheme

    private var effectiveScheme: ColorScheme {
        switch popoverTheme {
        case "light": return .light
        case "dark":  return .dark
        default:      return systemColorScheme
        }
    }

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 23, style: .continuous)

        if #available(macOS 26.0, *) {
            content
                .environment(\.colorScheme, effectiveScheme)
                .glassEffect(.regular, in: shape)
                .overlay {
                    shape.strokeBorder(
                        Color.primary.opacity(effectiveScheme == .dark ? 0.12 : 0.08),
                        lineWidth: 0.7
                    )
                }
        } else {
            content
                .environment(\.colorScheme, effectiveScheme)
                .background(.regularMaterial, in: shape)
                .overlay {
                    shape.strokeBorder(
                        Color.primary.opacity(0.10),
                        lineWidth: 0.7
                    )
                }
        }
    }
}
