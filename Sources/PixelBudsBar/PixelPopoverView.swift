import SwiftUI
import MaestroIOBluetooth

struct PixelColors {
    let isDark: Bool

    // Toni ricavati dal colore di accento del Mac (grafite = grigi)
    private func tone(_ sat: CGFloat, _ bri: CGFloat) -> Color {
        let accent = NSColor.controlAccentColor.usingColorSpace(.sRGB) ?? .systemBlue
        let strength = min(1, accent.saturationComponent / 0.7)
        return Color(hue: Double(accent.hueComponent), saturation: Double(sat * strength), brightness: Double(bri))
    }
    var surface: Color { isDark ? tone(0.25, 0.10) : tone(0.04, 0.99) }
    var disk: Color { isDark ? tone(0.22, 0.17) : tone(0.09, 0.93) }
    var textColor: Color { isDark ? tone(0.07, 0.91) : tone(0.20, 0.11) }
    var header: Color { isDark ? tone(0.40, 0.85) : tone(0.75, 0.42) }
    var pillIdle: Color { isDark ? tone(0.25, 0.20) : tone(0.10, 0.93) }
    var pillActive: Color { isDark ? tone(0.65, 0.45) : tone(0.35, 0.93) }
    var pillIcon: Color { isDark ? tone(0.30, 0.96) : tone(0.90, 0.28) }
    var green: Color { Color(red: 0.27, green: 0.76, blue: 0.40) }
    var badgeIcon: Color { Color(red: 0.05, green: 0.16, blue: 0.08) }
}

struct PixelPopoverView: View {
    let snap: BudsViewModel.BudsSnapshot
    let live: Bool
    let colorScheme: ColorScheme
    let monochromeStyle: Bool
    let onSelectAnc: (MaestroPw_AncState) -> Void
    let ancIconProvider: (String, Bool) -> AnyView
    var accentTick = 0

    private var isDark: Bool { colorScheme == .dark }

    private var pal: PixelColors { PixelColors(isDark: isDark) }
    private var surface: Color { pal.surface }
    private var disk: Color { pal.disk }
    private var textColor: Color { pal.textColor }
    private var header: Color { pal.header }
    private var pillIdle: Color { pal.pillIdle }
    private var pillActive: Color { pal.pillActive }
    private var pillIcon: Color { pal.pillIcon }
    private var green: Color { pal.green }
    private var badgeIcon: Color { pal.badgeIcon }

    // Misure in proporzione allo screenshot (diametro anello = 1)
    private let ring: CGFloat = 76
    private var line: CGFloat { ring * 0.078 }
    private var badge: CGFloat { ring * 0.30 }
    private let gap: CGFloat = 0.16

    private var modes: [(MaestroPw_AncState, LocalizedStringKey, String)] {
        var list: [(MaestroPw_AncState, LocalizedStringKey, String)] = [
            (.active, "Noise cancel", "noise_control_on_24px"),
            (.off, "Off", "noise_control_off_24px"),
        ]
        if snap.supportsAdaptiveAnc {
            list.append((.adaptive, "Adaptive mode", "ear_sound_24px"))
        }
        list.append((.aware, "Transparency", "noise_aware_24px"))
        return list
    }

    private var caseIsOpen: Bool {
        live && ((snap.leftInCase && !snap.leftStale) || (snap.rightInCase && !snap.rightStale))
    }
    private var caseIsLive: Bool { snap.caseChargingKnown && snap.caseBattery > 0 }
    private var casePercent: Int {
        caseIsLive ? Int(snap.caseBattery) : (BudsViewModel.cachedCaseBattery() ?? 0)
    }

    var body: some View {
        VStack(spacing: 16) {
            HStack(alignment: .top, spacing: 0) {
                ringCard("left_bud", size: ring * 0.54, percent: Int(snap.leftBattery),
                         charging: snap.leftCharging, stale: snap.leftStale || !live,
                         label: String(localized: "Left", comment: "Earbud side label"))
                ringCard(caseIsOpen ? "case_open" : "case_closed", size: ring * 0.68, percent: casePercent,
                         charging: snap.caseCharging, stale: !live || ((!caseIsLive || snap.caseStale) && BudsViewModel.caseReadingIsOld),
                         label: String(localized: "Case", comment: "Battery case label"))
                ringCard("right_bud", size: ring * 0.54, percent: Int(snap.rightBattery),
                         charging: snap.rightCharging, stale: snap.rightStale || !live,
                         label: String(localized: "Right", comment: "Earbud side label"))
            }
            .padding(.top, badge / 2)

            if live && !snap.bothInCase {
                ancSection
            }
        }
        .padding(.top, 4)
        .frame(maxWidth: .infinity)
        .animation(.spring(response: 0.3, dampingFraction: 0.75), value: snap.anc)
    }

    private func ringCard(_ icon: String, size: CGFloat, percent: Int, charging: Bool, stale: Bool, label: String) -> some View {
        let value = max(0, min(100, percent))
        let span = (1 - gap) * CGFloat(value) / 100

        return VStack(spacing: 7) {
            ZStack {
                Circle().fill(disk).padding(line * 1.2)
                arc(from: gap / 2, to: 1 - gap / 2, color: disk)
                if value > 0 {
                    arc(from: gap / 2, to: gap / 2 + span, color: (charging || value > 50 ? green : batteryColor(value, charging: false)).opacity(stale ? 0.5 : 1))
                }
                image(icon)
                    .frame(width: size, height: size)
                    .opacity(stale ? 0.6 : 1)
                badgeView(charging: charging, level: value)
                    .opacity(value > 0 ? (stale ? 0.6 : 1) : 0.3)
                    .offset(y: -(ring - line) / 2)
            }
            .frame(width: ring, height: ring)

            Text(verbatim: value > 0 ? "\(label): \(value)%" : "\(label): --")
                .font(.system(size: 12.5, weight: .medium, design: .rounded))
                .foregroundStyle(textColor.opacity(stale ? 0.6 : 1))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity)
    }

    private func arc(from: CGFloat, to: CGFloat, color: Color) -> some View {
        Circle()
            .trim(from: from, to: to)
            .stroke(color, style: StrokeStyle(lineWidth: line, lineCap: .round))
            .rotationEffect(.degrees(-90))
            .padding(line / 2)
    }

    private func badgeView(charging: Bool, level: Int) -> some View {
        ZStack {
            Circle().fill(charging || level > 50 || level <= 0 ? green : batteryColor(level, charging: false))
            if charging {
                Image(systemName: "bolt.fill")
                    .font(.system(size: badge * 0.56, weight: .bold))
                    .foregroundStyle(badgeIcon)
            } else {
                // Batteria verticale come nell'app
                VStack(spacing: 0) {
                    RoundedRectangle(cornerRadius: 0.5).frame(width: badge * 0.17, height: badge * 0.09)
                    RoundedRectangle(cornerRadius: 1.5).frame(width: badge * 0.34, height: badge * 0.52)
                        .overlay(alignment: .top) {
                            Rectangle().fill(level > 50 || level <= 0 ? green : batteryColor(level, charging: false))
                                .frame(width: badge * 0.18, height: badge * 0.36 * CGFloat(100 - level) / 100)
                                .padding(.top, badge * 0.08)
                        }
                }
                .foregroundStyle(badgeIcon)
            }
        }
        .frame(width: badge, height: badge)
    }

    @ViewBuilder private func image(_ name: String) -> some View {
        if let nsImage = BudsAsset.image(named: name) {
            Image(nsImage: nsImage).resizable().interpolation(.high).aspectRatio(contentMode: .fit)
        } else {
            Image(systemName: "earbuds").font(.system(size: 20))
        }
    }

    private var ancSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(String(localized: "Active Noise Control", comment: "ANC section header (Google style)"))
                .font(.system(size: 12, weight: .medium, design: .rounded))
                .foregroundStyle(header)
                .padding(.horizontal, 6)

            HStack(alignment: .top, spacing: 2) {
                ForEach(Array(modes.enumerated()), id: \.element.0) { index, item in
                    let mode = item.0
                    let label = item.1
                    let icon = item.2
                    let selected = snap.anc == mode
                    // Gruppo unito come nell'app: estremi e selezionato tondi
                    let left: CGFloat = selected || index == 0 ? 22 : 6
                    let right: CGFloat = selected || index == modes.count - 1 ? 22 : 6
                    let shape = UnevenRoundedRectangle(topLeadingRadius: left, bottomLeadingRadius: left,
                                                       bottomTrailingRadius: right, topTrailingRadius: right,
                                                       style: .continuous)
                    Button {
                        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                        onSelectAnc(mode)
                    } label: {
                        VStack(spacing: 6) {
                            modeIcon(mode, icon)
                                .foregroundStyle(selected ? pal.segSelectedIcon : pal.segIcon)
                                .frame(maxWidth: .infinity, minHeight: 44, maxHeight: 44)
                                .background(shape.fill(selected ? pal.segSelected : pal.segIdle))
                            Text(label)
                                .font(.system(size: 11, weight: selected ? .bold : .medium, design: .rounded))
                                .foregroundStyle(textColor)
                                .multilineTextAlignment(.center)
                                .lineLimit(3)
                                .minimumScaleFactor(0.8)
                                .fixedSize(horizontal: false, vertical: true)
                                .frame(height: 42)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(PixelPressStyle())
                }
            }
        }
    }

    private func modeIcon(_ mode: MaestroPw_AncState, _ name: String) -> some View {
        // L'adattiva dell'app Pixel è l'orecchio tratteggiato con una stellina
        ancIconProvider(mode == .adaptive ? "noise_aware_24px" : name, true)
            .scaleEffect(1.35)
            .overlay(alignment: .topTrailing) {
                if mode == .adaptive {
                    Image(systemName: "sparkle")
                        .font(.system(size: 9, weight: .bold))
                        .offset(x: 6, y: -5)
                }
            }
    }
}

extension PixelColors {
    var segSelected: Color { isDark ? tone(0.22, 0.80) : tone(0.85, 0.42) }
    var segSelectedIcon: Color { isDark ? tone(0.45, 0.26) : tone(0.03, 1.0) }
    var segIdle: Color { isDark ? tone(0.45, 0.24) : tone(0.14, 0.91) }
    var segIcon: Color { isDark ? tone(0.22, 0.80) : tone(0.80, 0.30) }
}

struct PixelPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.93 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.6), value: configuration.isPressed)
    }
}
