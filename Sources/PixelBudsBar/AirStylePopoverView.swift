import SwiftUI
import MaestroIOBluetooth

/// Stile "Apple 2": come il menu audio di macOS, modalità in elenco verticale.
struct AirStylePopoverView: View {
    let snap: BudsViewModel.BudsSnapshot
    let live: Bool
    let showConversation: Bool
    let onSelectAnc: (MaestroPw_AncState) -> Void
    let onConversation: (Bool) -> Void

    @State private var hovered: MaestroPw_AncState?

    private var modes: [(MaestroPw_AncState, LocalizedStringKey, String)] {
        var list: [(MaestroPw_AncState, LocalizedStringKey, String)] = [
            (.off, "Off (Apple)", "person.fill"),
            (.aware, "Transparency", "person.wave.2.fill"),
        ]
        if snap.supportsAdaptiveAnc {
            list.append((.adaptive, "Adaptive", "sparkles"))
        }
        list.append((.active, "Noise cancel", "person.crop.circle.badge.checkmark"))
        return list
    }

    private var caseLevel: Int {
        snap.caseChargingKnown && snap.caseBattery > 0 ? Int(snap.caseBattery) : (BudsViewModel.cachedCaseBattery() ?? 0)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 0) {
                battery("left_bud", "Left", Int(snap.leftBattery), snap.leftCharging, snap.leftStale || !live)
                battery("right_bud", "Right", Int(snap.rightBattery), snap.rightCharging, snap.rightStale || !live)
                battery("case_closed", "Case", caseLevel, snap.caseCharging,
                        !live || ((snap.caseStale || !snap.caseChargingKnown) && BudsViewModel.caseReadingIsOld))
            }
            .padding(.vertical, 10)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.primary.opacity(0.06)))

            if live && !snap.bothInCase {
                Text("Noise Control")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 4)

                VStack(spacing: 2) {
                    ForEach(modes, id: \.0) { item in
                        row(item.0, item.1, item.2)
                    }
                    if showConversation, let on = snap.conversationDetection {
                        Divider().padding(.horizontal, 8).padding(.vertical, 3)
                        HStack(spacing: 10) {
                            circle("person.wave.2.fill", selected: on)
                            Text("Conversation detection").font(.system(size: 13))
                            Spacer()
                            Toggle("", isOn: Binding(get: { on }, set: { onConversation($0) }))
                                .toggleStyle(.switch)
                                .controlSize(.mini)
                                .labelsHidden()
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                    }
                }
                .padding(6)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.primary.opacity(0.06)))
            }
        }
    }

    private func circle(_ symbol: String, selected: Bool) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(selected ? Color.white : Color.primary)
            .frame(width: 28, height: 28)
            .background(Circle().fill(selected ? Color.accentColor : Color.primary.opacity(0.10)))
    }

    private func row(_ mode: MaestroPw_AncState, _ label: LocalizedStringKey, _ symbol: String) -> some View {
        Button {
            onSelectAnc(mode)
        } label: {
            HStack(spacing: 10) {
                AppleNoiseIcon(mode: mode)
                    .foregroundStyle(snap.anc == mode ? Color.white : Color.primary)
                    .frame(width: 28, height: 28)
                    .background(Circle().fill(snap.anc == mode ? Color.accentColor : Color.primary.opacity(0.10)))
                Text(label).font(.system(size: 13))
                Spacer()
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.primary.opacity(hovered == mode ? 0.08 : 0)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { inside in
            if inside { hovered = mode } else if hovered == mode { hovered = nil }
        }
    }

    private func battery(_ icon: String, _ label: LocalizedStringKey, _ level: Int, _ charging: Bool, _ stale: Bool) -> some View {
        VStack(spacing: 4) {
            BudsIconView(resourceName: icon, fallbackSymbol: "earbuds", size: 34)
                .frame(height: 36)
            Text(label).font(.system(size: 11)).foregroundStyle(.secondary)
            HStack(spacing: 3) {
                Text(verbatim: level > 0 ? "\(level)%" : "--")
                    .font(.system(size: 12, weight: .medium).monospacedDigit())
                    .foregroundStyle(level > 0 && level <= 50 && !charging ? batteryColor(level, charging: false) : Color.primary)
                if charging {
                    Image(systemName: "bolt.fill").font(.system(size: 9)).foregroundStyle(.green)
                }
            }
        }
        .opacity(stale ? 0.5 : 1)
        .frame(maxWidth: .infinity)
    }
}
