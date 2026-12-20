import AppKit
import SwiftUI

struct LiquidGlassSurface<Content: View>: View {
@Environment(\.colorScheme) private var colorScheme
let cornerRadius: CGFloat
@ViewBuilder let content: () -> Content

var body: some View {
    ZStack {
        if #available(macOS 26.0, *) {
            // Base di leggibilità simmetrica per evitare l'effetto "lavato" in Chiaro
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .fill(baseTint)
                .glassEffect(.regular.interactive(), in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .stroke(rimStroke, lineWidth: 0.75)
                )
        } else {
            VisualEffectBackdrop(material: .popover, blendingMode: .behindWindow)
                .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(baseTint)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .stroke(rimStroke, lineWidth: 0.75)
                )
        }

        content()
    }
    .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
}

private var baseTint: Color {
    colorScheme == .dark
        ? Color.black.opacity(0.14)
        : Color.white.opacity(0.32)
}

private var rimStroke: LinearGradient {
    if colorScheme == .dark {
        return LinearGradient(
            colors: [Color.white.opacity(0.26), Color.white.opacity(0.06)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    } else {
        return LinearGradient(
            colors: [Color.white.opacity(0.85), Color.black.opacity(0.12)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }
}
}

private struct VisualEffectBackdrop: NSViewRepresentable {
let material: NSVisualEffectView.Material
let blendingMode: NSVisualEffectView.BlendingMode

func makeNSView(context: Context) -> NSVisualEffectView {
    let view = NSVisualEffectView()
    view.material = material
    view.blendingMode = blendingMode
    view.state = .active
    return view
}

func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
    nsView.material = material
    nsView.blendingMode = blendingMode
}
}
