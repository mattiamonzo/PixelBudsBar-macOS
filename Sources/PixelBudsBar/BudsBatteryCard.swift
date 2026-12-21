import SwiftUI

struct BudsBatteryCard: View {
    struct Item: Identifiable {
        let id = UUID()
        let title: String
        let percent: Int
        let isCase: Bool
    }

    let items: [Item]

    var body: some View {
        VStack(spacing: 12) {
            ForEach(items) { item in
                HStack(spacing: 12) {
                    budIcon(isCase: item.isCase)
                        .frame(width: 26, height: 26)

                    Text(item.title)
                        .font(.system(size: 13.5, weight: .medium))
                        .lineLimit(1)

                    Spacer(minLength: 16)

                    Text("\(item.percent)%")
                        .font(.system(size: 13, weight: .medium).monospacedDigit())
                        .foregroundStyle(.secondary)
                        .frame(width: 42, alignment: .trailing)

                    BatteryCapsuleBar(percent: item.percent)
                        .frame(width: 64, height: 6)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 13)
        .background(.quaternary.opacity(0.65), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    @ViewBuilder
    private func budIcon(isCase: Bool) -> some View {
        Image(isCase ? "BudsCaseIcon" : "BudSingleIcon")
            .resizable()
            .scaledToFit()
    }
}

private struct BatteryCapsuleBar: View {
    let percent: Int

    private var fillColor: Color {
        if percent <= 15 { return .red }
        if percent <= 25 { return .orange }
        return .green
    }

    var body: some View {
        GeometryReader { geo in
            let clamped = max(0, min(100, percent))
            let ratio = CGFloat(clamped) / 100
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(.primary.opacity(0.14))
                Capsule()
                    .fill(fillColor)
                    .frame(width: geo.size.width * ratio)
            }
        }
    }
}
