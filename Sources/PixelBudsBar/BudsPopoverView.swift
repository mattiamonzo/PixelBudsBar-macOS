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
    @State private var accentTick = 0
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
        let _ = accentTick
        return GlassEffectContainer(spacing: 12) {
        VStack(alignment: .leading, spacing: 12) {
            header

            if model.linkStuck {
                stuckLinkCard()
            }

            if let snap = model.snapshot {
                let live = model.showsLiveData
                if namingStyle == "apple" {
                    VStack(alignment: .leading, spacing: 12) {
                        batteryRows(snap, live: live)
                        if live && !snap.bothInCase {
                            ancControl(snap)
                        }
                    }
                } else {
                    PixelPopoverView(
                        snap: snap,
                        live: live,
                        colorScheme: colorScheme,
                        monochromeStyle: monochromeStyle,
                        onSelectAnc: { mode in ancBinding(snap).wrappedValue = mode },
                        rowsContent: AnyView(batteryRows(snap, live: live)),
                        ancIconProvider: { name, isSvg in AnyView(ancIcon(name: name, isCustomSvg: isSvg)) },
                        accentTick: accentTick
                    )
                }
            }

            if let writeError = model.lastWriteError {
                writeErrorBanner(writeError)
            }
        }
        .padding(outerPadding)
        .frame(minWidth: targetWidth == nil ? 228 : targetWidth, maxWidth: targetWidth)
        .environment(\.colorScheme, colorScheme)
        .modifier(LiquidGlassModifier())
        .onAppear {
            Task { @MainActor in
                model.clearSnapshotIfExpired()
                model.acquireConnection()
            }
        }
        .onDisappear { Task { @MainActor in model.releaseConnection() } }
        .onReceive(NotificationCenter.default.publisher(for: NSColor.systemColorsDidChangeNotification).receive(on: RunLoop.main)) { _ in accentTick += 1 }
    }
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
        .padding(10)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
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
                        tint: convOn ? (monochromeStyle ? .primary : .accentColor) : .primary,
                        isActive: convOn,
                        showSlash: !convOn,
                        isEnabled: true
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
        let pixel = namingStyle != "apple"
        let pal = PixelColors(isDark: colorScheme == .dark)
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
        .foregroundStyle(pixel ? pal.pillIcon : (isActive ? Color.accentColor : tint))

        let base = Button(action: action) {
            icon
                .frame(width: 30, height: 30)
                .background {
                    if isActive {
                        Circle().fill(pixel ? pal.pillActive : Color.white)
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
        } else if pixel {
            base.background(Circle().fill(pal.pillIdle))
        } else {
            base.glassEffect(.clear, in: Circle())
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
                .animation(.spring(response: 0.32, dampingFraction: 0.76), value: namingStyle)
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

    private func stuckLinkCard() -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(String(localized: "The Mac's Bluetooth channel to the buds is stuck", comment: "Notice when the system RFCOMM channel is wedged"),
                  systemImage: "exclamationmark.triangle.fill")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.orange)
                .fixedSize(horizontal: false, vertical: true)
            Text("Audio is fine, but battery and settings can't update. Resetting the link fixes it; sound drops for a few seconds.",
                 comment: "Explains the stuck-channel state and the reset")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Button {
                model.resetBluetoothLink()
            } label: {
                Text(String(localized: "Reset Bluetooth link", comment: "Button that drops and restores the Bluetooth link"))
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.glass)
            .controlSize(.regular)
            .padding(.top, 2)
        }
        .padding(14)
        .frame(width: 280, alignment: .leading)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private struct PixelPalette {
        let isApple: Bool
        let colorScheme: ColorScheme
        let monochrome: Bool

        var surfaceContainer: Color {
            colorScheme == .dark
                ? Color(red: 0x1E/255, green: 0x20/255, blue: 0x25/255)
                : Color(red: 0xF0/255, green: 0xF4/255, blue: 0xF9/255)
        }
        var surfaceHigh: Color {
            colorScheme == .dark
                ? Color(red: 0x2A/255, green: 0x2E/255, blue: 0x37/255)
                : Color(red: 0xE3/255, green: 0xE8/255, blue: 0xF1/255)
        }
        var selectedBg: Color {
            if monochrome { return Color.accentColor }
            return colorScheme == .dark
                ? Color(red: 0x00/255, green: 0x4A/255, blue: 0x77/255)
                : Color(red: 0xD3/255, green: 0xE3/255, blue: 0xFD/255)
        }
        var selectedFg: Color {
            if monochrome || isApple { return Color.white }
            return colorScheme == .dark
                ? Color(red: 0xC2/255, green: 0xE7/255, blue: 0xFF/255)
                : Color(red: 0x04/255, green: 0x1E/255, blue: 0x49/255)
        }
    }

    private var pixelPalette: PixelPalette {
        PixelPalette(isApple: namingStyle == "apple", colorScheme: colorScheme, monochrome: monochromeStyle)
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
                if let savedPct = BudsViewModel.cachedCaseBattery() {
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
        .background {
            let pal = pixelPalette
            if pal.isApple {
                RoundedRectangle(cornerRadius: 17, style: .continuous)
                    .fill(.clear)
                    .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 17, style: .continuous))
            } else {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(pal.surfaceContainer)
                    .overlay(
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .strokeBorder(pal.surfaceHigh, lineWidth: 1)
                    )
            }
        }
    }


    @ViewBuilder
    private func ancIcon(name: String, isCustomSvg: Bool) -> some View {
        if isCustomSvg,
           let url = Bundle.module.url(forResource: name, withExtension: "svg"),
           let nsImage = NSImage(contentsOf: url) {
            let _ = (nsImage.isTemplate = true)
            Image(nsImage: nsImage)
                .renderingMode(.template)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(width: 17, height: 17)
        } else {
            Image(systemName: name)
                .font(.system(size: 14, weight: .medium))
        }
    }

    private func ancControl(_ snap: BudsViewModel.BudsSnapshot) -> some View {
        let modes: [(MaestroPw_AncState, LocalizedStringKey, String, Color)] = {
            let isApple = (namingStyle == "apple")
            var list: [(MaestroPw_AncState, LocalizedStringKey, String, Color)] = [
                (.active, isApple ? LocalizedStringKey("ANC") : LocalizedStringKey("Noise cancel"), isApple ? "waveform.circle.fill" : "noise_control_on_24px", .blue),
                (.off, isApple ? LocalizedStringKey("Off (Apple)") : LocalizedStringKey("Off"), isApple ? "circle.slash" : "noise_control_off_24px", .gray.opacity(0.9)),
            ]
            if snap.supportsAdaptiveAnc {
                list.append((.adaptive, isApple ? LocalizedStringKey("Adaptive") : LocalizedStringKey("Adaptive mode"), isApple ? "sparkles" : "ear_sound_24px", .purple))
            }
            list.append((.aware, "Transparency", isApple ? "ear" : "noise_aware_24px", .green))
            return list
        }()


        let pillShape = RoundedRectangle(cornerRadius: namingStyle == "apple" ? 13 : 23, style: .continuous)

        let activeColor: Color = {
            if monochromeStyle { return Color.accentColor }
            if namingStyle != "apple" {
                return colorScheme == .dark
                    ? Color(red: 0x00/255, green: 0x4A/255, blue: 0x77/255)
                    : Color(red: 0xD3/255, green: 0xE3/255, blue: 0xFD/255)
            }
            return modes.first(where: { $0.0 == snap.anc })?.3 ?? .blue
        }()

        return VStack(alignment: .leading, spacing: 6) {
            Text(namingStyle == "apple" ? String(localized: "Noise Control", comment: "ANC section header (Apple style)") : String(localized: "Active Noise Control", comment: "ANC section header (Google style)"))
                .contentTransition(.opacity)
                .animation(.spring(response: 0.32, dampingFraction: 0.76), value: namingStyle)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.primary.opacity(0.85))
                .padding(.horizontal, 2)

            GeometryReader { geo in
                let count = CGFloat(modes.count)
                let spacing: CGFloat = 4
                let segWidth = (geo.size.width - spacing * (count - 1)) / count
                let activeIndex = modes.firstIndex(where: { $0.0 == snap.anc })

                ZStack(alignment: .leading) {
                    if let activeIndex {
                        pillShape
                            .fill(activeColor)
                            .frame(width: segWidth, height: 46)
                            .offset(x: CGFloat(activeIndex) * (segWidth + spacing))
                            .animation(.bouncy(duration: 0.34, extraBounce: 0.16), value: snap.anc)
                    }

                    HStack(spacing: spacing) {
                        ForEach(modes, id: \.0) { mode, label, symbol, _ in
                            let isSelected = snap.anc == mode
                            Button {
                                NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                                ancBinding(snap).wrappedValue = mode
                            } label: {
                                VStack(spacing: 2) {
                                    ancIcon(name: symbol, isCustomSvg: symbol.hasSuffix("_24px"))
                                        .frame(height: 18)
                                    Text(label)
                                        .font(.system(size: 10, weight: .medium))
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.75)
                                }
                                .padding(.horizontal, 4)
                                .frame(width: segWidth, height: 46)
                                .foregroundStyle(
                                    isSelected
                                        ? (namingStyle == "apple" || monochromeStyle
                                            ? Color.white
                                            : (colorScheme == .dark
                                                ? Color(red: 0xC2/255, green: 0xE7/255, blue: 0xFF/255)
                                                : Color(red: 0x04/255, green: 0x1E/255, blue: 0x49/255)))
                                        : (colorScheme == .dark ? Color.secondary : Color.primary.opacity(0.78))
                                )
                                .scaleEffect(isSelected ? 1.01 : 1.0)
                                .contentShape(pillShape)
                            }
                            .buttonStyle(.plain)
                            .disabled(snap.bothInCase)
                        }
                    }
                }
            }
            .frame(height: 46)
            .padding(4)
            .frame(maxWidth: .infinity)
            .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 17, style: .continuous))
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
        .animation(.bouncy(duration: 0.32, extraBounce: 0.14), value: showBoltColumn)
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
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.primary.opacity(0.14))
                if percent > 0 {
                    Capsule()
                        .fill(baseColor)
                        .frame(width: max(geo.size.height, geo.size.width * fraction))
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
    @AppStorage("namingStyle") private var namingStyle = "google"
    @State private var accentTick = 0

    private var effectiveScheme: ColorScheme {
        switch popoverTheme {
        case "light": return .light
        case "dark":  return .dark
        default:      return systemColorScheme
        }
    }

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 23, style: .continuous)
        let _ = accentTick
        if namingStyle == "apple" {
            content
                .environment(\.colorScheme, effectiveScheme)
                .glassEffect(.regular, in: shape)
        } else {
            content
                .environment(\.colorScheme, effectiveScheme)
                .background(shape.fill(PixelColors(isDark: effectiveScheme == .dark).surface))
                .onReceive(NotificationCenter.default.publisher(for: NSColor.systemColorsDidChangeNotification).receive(on: RunLoop.main)) { _ in accentTick += 1 }
        }
    }
}
