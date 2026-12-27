import SwiftUI
import MaestroIOBluetooth

/// Icone delle modalità come nel menu AirPods: persona + alone.
struct AppleNoiseIcon: View {
    let mode: MaestroPw_AncState

    var body: some View {
        ZStack {
            Image(systemName: "person.fill")
                .font(.system(size: mode == .off ? 13 : 10, weight: .semibold))
            if mode == .active {
                Capsule().stroke(lineWidth: 1.5).frame(width: 15, height: 18)
            }
            if mode == .aware {
                Capsule().stroke(style: StrokeStyle(lineWidth: 1.6, lineCap: .round, dash: [0.1, 3.4]))
                    .frame(width: 16, height: 19)
            }
            if mode == .adaptive {
                Image(systemName: "sparkle")
                    .font(.system(size: 8, weight: .bold))
                    .offset(x: 7, y: -6)
            }
        }
        .frame(width: 20, height: 20)
    }
}
