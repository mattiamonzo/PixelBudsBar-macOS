import SwiftUI

/// Colore della batteria, uguale in tutti gli stili del popover.
func batteryColor(_ percent: Int, charging: Bool) -> Color {
    if charging { return .green }
    if percent <= 20 { return .red }
    if percent <= 50 { return Color(red: 0.98, green: 0.74, blue: 0.02) }
    return .green
}
