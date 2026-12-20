import SwiftUI
import MaestroIOBluetooth

private final class SpinBox: ObservableObject {
    @Published var angle: Double = 0
}

struct BudsPopoverView: View {
    @ObservedObject var model: BudsViewModel
    @Namespace private var ancNamespace
    @StateObject private var spin = SpinBox()
    @AppStorage("useLiquidGlass") private var useLiquidGlass: Bool = true
    @Environment(\.colorScheme) private var envScheme
    @AppStorage("pixelBudsBar.appearanceMode") private var appearanceRaw = "system"
    private var innerFill: Color {
        return colorScheme == .dark ? Color.white.opacity(0.08) : Color.black.opacity(0.055)
    }
    private var colorScheme: ColorScheme { useLiquidGlass ? .dark : envScheme }

private var panelBackground: Color {
    colorScheme == .dark
        ? Color(nsColor: NSColor(calibratedWhite: 0.12, alpha: 0.52))
        : Color(nsColor: NSColor(calibratedWhite: 0.96, alpha: 0.58))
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
            } else {
                connectingPlaceholder
            }

            if let writeError = model.lastWriteError {
                writeErrorBanner(writeError)
            }


        }
        .padding(16)
        .frame(width: 296)
        .environment(\.colorScheme, colorScheme)
        .modifier(LiquidGlassModifier(enabled: useLiquidGlass))
        .onAppear { model.acquireConnection() }
        .onDisappear { model.releaseConnection() }
    }

    /// Shown whenever there's no live session: the rows below are whatever
    /// the buds last told us, so say how old they are.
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
        .background(
            RoundedRectangle(cornerRadius: 6)
                .fill(.quaternary.opacity(0.5))
        )
    }

    /// Explains dimmed rows while connected. The case has no radio of its
    /// own: it reports only through a bud docked in it, and a docked bud
    /// goes quiet when the lid closes. So the wording depends on why we've
    /// lost sight of it.
    private func staleNotice(_ snap: BudsViewModel.BudsSnapshot) -> some View {
        let icon: String
        let title: String
        let detail: String?
        let since = snap.staleSince.map { $0.formatted(.dateTime.hour().minute()) }
        if snap.leftStale || snap.rightStale {
            // A docked bud stopped reporting: the lid is shut on it.
            icon = "lock.fill"
            title = String(localized: "Case closed — charge state unknown", comment: "Notice when the case lid is closed on a docked bud")
            detail = since.map { String(localized: "Dimmed levels are from \($0)", comment: "Time the last known battery levels were read") }
        } else if !snap.leftInCase && !snap.rightInCase {
            // Both buds are out, so nothing can relay the case's status.
            icon = "info.circle"
            title = String(localized: "Case out of reach — no bud in it", comment: "Notice when neither bud is docked, so the case can't report")
            detail = since.map { String(localized: "The case reports through a docked bud. Its level is from \($0).", comment: "Why the case level is old, and when it was read") }
        } else {
            icon = "questionmark.circle"
            title = String(localized: "Case charge state unknown", comment: "Notice when the case stopped reporting for an unclear reason")
            detail = since.map { String(localized: "Dimmed levels are from \($0)", comment: "Time the last known battery levels were read") }
        }
        return HStack(alignment: .top, spacing: 6) {
            Image(systemName: icon)
                .foregroundStyle(.secondary)
                .imageScale(.small)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.caption)
                if let detail {
                    Text(detail)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(8)
        .background(
            RoundedRectangle(cornerRadius: 6)
                .fill(.quaternary.opacity(0.5))
        )
    }

    /// Small inline banner for failed setting writes (e.g. ANC change rejected
    /// because the buds aren't in ears). The connection itself is still fine.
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
        .background(
            RoundedRectangle(cornerRadius: 6)
                .fill(.orange.opacity(0.1))
        )
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(model.snapshot?.deviceName ?? "Pixel Buds")
                    .font(.system(size: 14, weight: .semibold))
                    .lineLimit(1)
                statusIndicator
                    .font(.system(size: 11))
            }
            Spacer(minLength: 4)
            HStack(spacing: 4) {
                Button {
                    withAnimation(.easeInOut(duration: 0.6)) {
                        spin.angle += 360
                    }
                    model.forceReconnect()
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.secondary)
                        .rotationEffect(.degrees(spin.angle))
                        .frame(width: 22, height: 20)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(String(localized: "Reconnect"))

                Button {
                    (NSApp.delegate as? AppDelegate)?.openSettings()
                } label: {
                    Image(systemName: "gearshape")
                        .font(.system(size: 12.5, weight: .regular))
                        .foregroundStyle(.secondary)
                        .frame(width: 22, height: 20)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(String(localized: "Settings…"))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.leading, 2)
    }

    private var statusIndicator: some View {
        Group {
            // During a short reconnect we keep showing "Connected" (see
            // BudsViewModel.showsLiveData) rather than flashing a spinner.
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
                    Text("Connected", comment: "Connection state label").foregroundStyle(.secondary)
                    if let codec = model.snapshot?.activeCodec {
                        Text("· \(codec)")
                            .foregroundStyle(.tertiary)
                    }
                }
            case .notConnected:
                HStack(spacing: 4) {
                    Circle().fill(.secondary).frame(width: 6, height: 6)
                    Text("Not connected", comment: "Connection state label").foregroundStyle(.secondary)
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

    private var connectingPlaceholder: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(0..<3, id: \.self) { _ in
                HStack {
                    RoundedRectangle(cornerRadius: 4).fill(.quaternary).frame(width: 60, height: 14)
                    Spacer()
                    RoundedRectangle(cornerRadius: 4).fill(.quaternary).frame(width: 40, height: 14)
                }
            }
        }
        .padding(.vertical, 4)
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
        VStack(spacing: 10) {
            BatteryRow(
                label: String(localized: "Left", comment: "Earbud side label"),
                percent: Int(snap.leftBattery),
                charging: snap.leftCharging,
                placement: snap.leftInCase ? String(localized: "in case", comment: "Earbud placement label") : nil,
                stale: snap.leftStale || !live
            )
            BatteryRow(
                label: String(localized: "Right", comment: "Earbud side label"),
                percent: Int(snap.rightBattery),
                charging: snap.rightCharging,
                placement: snap.rightInCase ? String(localized: "in case", comment: "Earbud placement label") : nil,
                stale: snap.rightStale || !live
            )
            let defaults = UserDefaults.standard
            let caseKey = "lastKnownCaseBattery"
            let timeKey = "lastKnownCaseTime"
            let maxAge: TimeInterval = 6 * 3600 // 6 ore: dopo sparisce come sul Pixel

            if snap.caseChargingKnown && snap.caseBattery > 0 {
                let _ = defaults.set(Int(snap.caseBattery), forKey: caseKey)
                let _ = defaults.set(Date().timeIntervalSince1970, forKey: timeKey)
                BatteryRow(
                    label: String(localized: "Case", comment: "Battery case label"),
                    percent: Int(snap.caseBattery),
                    charging: snap.caseCharging,
                    placement: nil,
                    stale: snap.caseStale || !live
                )
            } else {
                let savedPct = defaults.integer(forKey: caseKey)
                let savedTime = defaults.double(forKey: timeKey)
                let isFresh = savedTime > 0 && (Date().timeIntervalSince1970 - savedTime) < maxAge
                if savedPct > 0 && isFresh {
                    BatteryRow(
                        label: String(localized: "Case", comment: "Battery case label"),
                        percent: savedPct,
                        charging: false,
                        placement: nil,
                        stale: true
                    )
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(innerFill)
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(colorScheme == .dark ? Color.white.opacity(0.10) : Color.black.opacity(0.14), lineWidth: 0.6)
                )
        )
    }

    private func ancControl(_ snap: BudsViewModel.BudsSnapshot) -> some View {
        let modes: [(MaestroPw_AncState, LocalizedStringKey, Color)] = {
            var list: [(MaestroPw_AncState, LocalizedStringKey, Color)] = [
                (.off, "Off", .gray.opacity(0.55)),
                (.active, "ANC", .blue),
                (.aware, "Transparency", .green),
            ]
            if snap.supportsAdaptiveAnc {
                list.append((.adaptive, "Adaptive", .purple))
            }
            return list
        }()

        return VStack(alignment: .leading, spacing: 6) {
            Text("Noise Control", comment: "ANC section title").font(.subheadline)
            HStack(spacing: 2) {
                ForEach(modes, id: \.0) { mode, label, color in
                    let isSelected = snap.anc == mode
                    Button {
                        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                        withAnimation(.spring(response: 0.32, dampingFraction: 0.72)) {
                            ancBinding(snap).wrappedValue = mode
                        }
                    } label: {
                        Text(label)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(isSelected ? Color.white : (colorScheme == .dark ? Color.secondary : Color.primary.opacity(0.72)))
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                            .padding(.vertical, 5)
                            .padding(.horizontal, 9)
                            .frame(maxWidth: .infinity)
                            .background {
                                if isSelected {
                                    if #available(macOS 26.0, *) {
                                        if useLiquidGlass {
                                            Capsule()
                                                .fill(
                                                    LinearGradient(
                                                        colors: [color.opacity(0.95), color.opacity(0.75)],
                                                        startPoint: .top,
                                                        endPoint: .bottom
                                                    )
                                                )
                                                .overlay(
                                                    Capsule()
                                                        .fill(
                                                            LinearGradient(
                                                                colors: [.white.opacity(0.42), .white.opacity(0.04), .clear],
                                                                startPoint: .top,
                                                                endPoint: .center
                                                            )
                                                        )
                                                )
                                                .overlay(
                                                    Capsule()
                                                        .strokeBorder(
                                                            LinearGradient(
                                                                colors: [.white.opacity(0.65), .white.opacity(0.18), .white.opacity(0.10)],
                                                                startPoint: .top,
                                                                endPoint: .bottom
                                                            ),
                                                            lineWidth: 0.9
                                                        )
                                                )
                                                .shadow(color: color.opacity(0.45), radius: 6, y: 2)
                                                .glassEffect(.clear.tint(color.opacity(0.22)), in: Capsule())
                                                .matchedGeometryEffect(id: "ancPill", in: ancNamespace)
                                        } else {
                                            Capsule()
                                                .fill(color.opacity(0.82))
                                                .overlay(
                                                    Capsule()
                                                        .strokeBorder(
                                                            LinearGradient(
                                                                colors: [.white.opacity(0.38), .white.opacity(0.08)],
                                                                startPoint: .top,
                                                                endPoint: .bottom
                                                            ),
                                                            lineWidth: 0.7
                                                        )
                                                )
                                                .glassEffect(.regular.tint(color.opacity(0.25)), in: Capsule())
                                                .matchedGeometryEffect(id: "ancPill", in: ancNamespace)
                                        }
                                    } else {
                                        Capsule()
                                            .fill(color.opacity(0.88))
                                    }
                                }
                            }
                    }
                    .buttonStyle(.plain)
                    .disabled(snap.bothInCase)
                }
            }
            .padding(3)
            .animation(.spring(response: 0.30, dampingFraction: 0.68), value: snap.anc)
            .background(
                Capsule()
                    .fill(innerFill)
                    .overlay(
                        Capsule()
                            .strokeBorder(colorScheme == .dark ? Color.white.opacity(0.12) : Color.black.opacity(0.15), lineWidth: 0.6)
                    )
            )
            .opacity(snap.bothInCase ? 0.5 : 1.0)
        }
    }

    /// Informational banner shown when both buds are sitting in the case.
    /// Most settings writes will fail with status 9 in that state, so we tell
    /// the user upfront instead of letting them discover it through errors.
    private var inCaseHint: some View {
        HStack(alignment: .top, spacing: 6) {
            Image(systemName: "info.circle")
                .foregroundStyle(.secondary)
                .imageScale(.small)
            Text("Buds are in the case. Take one out and wear it to change settings.", comment: "In-case hint banner")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(8)
        .background(
            RoundedRectangle(cornerRadius: 6)
                .fill(Color.secondary.opacity(0.08))
        )
    }

    private func ancBinding(_ snap: BudsViewModel.BudsSnapshot) -> Binding<MaestroPw_AncState> {
        Binding(
            get: { snap.anc },
            set: { model.setAnc($0) }
        )
    }
}

private struct BatteryRow: View {
    @AppStorage("useLiquidGlass") private var useLiquidGlass: Bool = true
    let label: String
    let percent: Int
    let charging: Bool
    let placement: String?
    /// Last-known level from a closed case: dimmed, with no charging bolt
    /// because we can't see whether it's charging.
    var stale = false

    /// Fixed-width columns so every row lines up and nothing shifts when the
    /// bolt or placement text comes and goes:
    /// label · placement · bolt · percent (room for "100%") · bar (fills the rest).
    var body: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 1) {
                Text(label)
                    .font(.system(size: 13, weight: .medium))
                    .lineLimit(1)
                if let placement {
                    Text(placement)
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: "bolt.fill")
                .foregroundStyle(.green)
                .imageScale(.small)
                .opacity(charging && !stale ? 1 : 0)
                .frame(width: 12)
            Text("\(percent)%")
                .font(.system(size: 12, weight: .medium, design: .rounded))
                .monospacedDigit()
                .frame(width: 36, alignment: .trailing)
            BatteryBar(percent: percent, charging: charging, liquid: useLiquidGlass)
                .frame(width: 72)
        }
        .opacity(stale ? 0.4 : 1)
    }
}

private struct BatteryBar: View {
    let percent: Int
    let charging: Bool
    var liquid: Bool = true

    private var fraction: CGFloat {
        CGFloat(max(0, min(100, percent))) / 100.0
    }

    private var baseColor: Color {
        if charging { return .green }
        if percent < 20 { return .red }
        if percent < 40 { return .orange }
        return .green
    }

    var body: some View {
        if liquid {
            GeometryReader { geo in
                let fillWidth = max(geo.size.height, geo.size.width * fraction)
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.white.opacity(0.14))
                        .overlay(
                            Capsule()
                                .strokeBorder(Color.white.opacity(0.12), lineWidth: 0.5)
                        )
                    if percent > 0 {
                        Capsule()
                            .fill(
                                LinearGradient(
                                    colors: [baseColor.opacity(0.95), baseColor.opacity(0.75)],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )
                            .overlay(
                                Capsule()
                                    .fill(
                                        LinearGradient(
                                            colors: [.white.opacity(0.45), .white.opacity(0.05), .clear],
                                            startPoint: .top,
                                            endPoint: .center
                                        )
                                    )
                            )
                            .overlay(
                                Capsule()
                                    .strokeBorder(
                                        LinearGradient(
                                            colors: [.white.opacity(0.40), .clear],
                                            startPoint: .top,
                                            endPoint: .bottom
                                        ),
                                        lineWidth: 0.5
                                    )
                            )
                            .shadow(color: baseColor.opacity(0.35), radius: 3, y: 1)
                            .frame(width: fillWidth)
                            .animation(.spring(response: 0.45, dampingFraction: 0.78), value: percent)
                    }
                }
            }
            .frame(height: 7)
        } else {
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(.quaternary)
                    Capsule()
                        .fill(percent < 20 ? .red : (percent < 40 ? .yellow : .green))
                        .frame(width: geo.size.width * fraction)
                }
            }
            .frame(height: 7)
        }
    }
}



private func resolvedColorScheme(appearanceRaw: String, liquid: Bool) -> ColorScheme? {
    if liquid { return .dark }
    switch appearanceRaw {
    case "light": return .light
    case "dark": return .dark
    default: return nil
    }
}

private struct LiquidGlassModifier: ViewModifier {
    let enabled: Bool
    @AppStorage("pixelBudsBar.appearanceMode") private var appearanceRaw = "system"
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        if #available(macOS 26.0, *), enabled {
            content
                .glassEffect(.clear, in: shape)
                .overlay(
                    shape.strokeBorder(
                        LinearGradient(
                            colors: [.white.opacity(0.55), .white.opacity(0.08), .white.opacity(0.05), .white.opacity(0.35)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 0.75
                    )
                    .allowsHitTesting(false)
                )
        } else {
            content
                .background(
                    shape.fill(
                        colorScheme == .dark
                            ? Color(nsColor: NSColor(calibratedWhite: 0.13, alpha: 0.97))
                            : Color(nsColor: NSColor(calibratedWhite: 0.97, alpha: 0.97))
                    )
                )
                .overlay(
                    shape.strokeBorder(
                        colorScheme == .dark ? Color.white.opacity(0.14) : Color.black.opacity(0.12),
                        lineWidth: 0.75
                    )
                    .allowsHitTesting(false)
                )
                .clipShape(shape)
        }
    }
}


func pixelBudsIsLight(_ raw: String) -> Bool {
    switch raw {
    case "light": return true
    case "dark": return false
    default: return NSApp.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .aqua
    }
}
