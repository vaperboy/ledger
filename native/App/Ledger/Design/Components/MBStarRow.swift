import SwiftUI

struct MBStarRow: View {
    let rating: Double
    let size: CGFloat
    let animated: Bool

    @Environment(\.ledgerReduceMotion) private var reduceMotion
    @State private var shownCount = 0

    private static let gap: CGFloat = 3

    @Environment(\.mbPalette) private var palette
    @Environment(\.mbAccent) private var accent

    var body: some View {
        HStack(spacing: Self.gap) {
            ForEach(0..<5, id: \.self) { i in star(i) }
        }
        .task(id: rating) { await reveal() }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(format: "%.1f out of 5 stars", rating))
    }

    private func fraction(_ i: Int) -> Double { min(1, max(0, rating - Double(i))) }

    private func star(_ i: Int) -> some View {
        let visible = !animated || shownCount > i
        return ZStack(alignment: .leading) {
            MBIconView(.star, size: size, color: MB.inkFaint)
            MBSymbolView("star.fill", size: size, weight: .regular)
                .foregroundStyle(palette.ink(MB.brassHi, accent))
                .mask(alignment: .leading) {
                    Rectangle().frame(width: size * fraction(i), height: size * 2)
                }
                .opacity(visible ? 1 : 0)
                .scaleEffect(visible || reduceMotion ? 1 : 0.8)
        }
        .frame(width: size, height: size)
    }

    private func reveal() async {
        guard animated else { return }
        shownCount = 0
        if reduceMotion {
            withAnimation(MBMotion.timed(.easeOut, MBMotion.quick)) { shownCount = 5 }
            return
        }
        for i in 0..<5 {
            if i > 0 { try? await Task.sleep(for: .milliseconds(90)) }
            if Task.isCancelled { return }
            withAnimation(MBMotion.enter) { shownCount = i + 1 }
            if fraction(i) >= 1 { MBHaptics.play(.tick) }
        }
    }
}
