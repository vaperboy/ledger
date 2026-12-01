import SwiftUI
import GameCore

struct MBTickerItem: Identifiable, Equatable {
    let id: String
    var label: String
    var value: Double
    var currency: Currency?
    var unit: String
    var decimals: Int
    var change: Double
    var headline: String?
}

struct MBTicker: View {
    var items: [MBTickerItem]
    var onTap: (String) -> Void

    @State private var rowWidth: CGFloat = 0
    @State private var offset: CGFloat = 0
    @State private var visible = false
    @Environment(\.mbAmbient) private var ambient
    @Environment(\.mbMotion) private var motion

    private static let speed: CGFloat = 28

    private var moving: Bool { visible && ambient.isRunning && motion.decorates && rowWidth > 0 }

    var body: some View {
        Group {
            if moving {
                HStack(spacing: MB.Space.xl) { row; row }
                    .fixedSize()
                    .offset(x: offset)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .clipped()
            } else {
                ScrollView(.horizontal) { row.padding(.horizontal, MB.Space.page) }
                    .scrollIndicators(.hidden)
            }
        }
        .frame(height: 32)
        .frame(maxWidth: .infinity)
        .background(MB.chromeTop)
        .overlay(alignment: .top) { Rectangle().fill(MB.hair).frame(height: MB.Stroke.hair) }
        .overlay(alignment: .bottom) { Rectangle().fill(MB.hair).frame(height: MB.Stroke.hair) }
        .mask {
            HStack(spacing: 0) {
                LinearGradient(colors: [.clear, .black], startPoint: .leading, endPoint: .trailing).frame(width: 24)
                Color.black
                LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing).frame(width: 24)
            }
        }
        .background(alignment: .leading) {
            row.fixedSize().hidden()
                .onGeometryChange(for: CGFloat.self) { $0.size.width + MB.Space.xl } action: { rowWidth = $0 }
        }
        .onAppear { visible = true; restart() }
        .onDisappear { visible = false; restart() }
        .onChange(of: moving) { _, _ in restart() }
        .onChange(of: rowWidth) { _, _ in restart() }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Market ticker")
        .accessibilityValue(items.map(spoken).joined(separator: "; "))
        .accessibilityAddTraits(.updatesFrequently)
        .accessibilityActions {
            ForEach(items) { item in
                Button(item.label) { onTap(item.id) }
            }
        }
    }

    private var row: some View {
        HStack(spacing: MB.Space.xl) {
            ForEach(items) { item in
                Button {
                    MBHaptics.play(.tick)
                    onTap(item.id)
                } label: { cell(item) }
                    .buttonStyle(.plain)
            }
        }
    }

    @ViewBuilder private func cell(_ item: MBTickerItem) -> some View {
        if let headline = item.headline {
            HStack(spacing: MB.Space.xs) {
                Circle().fill(MB.info).frame(width: 6, height: 6)
                Text(headline).mbText(.micro, color: MB.inkSoft).lineLimit(1)
            }
        } else {
            HStack(spacing: MB.Space.xs) {
                Text(item.label).mbText(.micro, color: MB.inkSoft)
                figure(item)
                MBPill(text: Self.signed(item.change), direction: item.change > 0.0005 ? .up : item.change < -0.0005 ? .down : .flat)
            }
        }
    }

    @ViewBuilder private func figure(_ item: MBTickerItem) -> some View {
        if let cur = item.currency {
            MBRollingFigure(value: item.value, currency: cur, role: .smallFigure, kind: .amount)
        } else {
            MBRollingFigure(value: item.value, format: { Self.plain($0, item.decimals) + item.unit })
        }
    }

    private func restart() {
        withTransaction(Transaction(animation: nil)) { offset = 0 }
        guard moving else { return }
        withAnimation(.linear(duration: Double(rowWidth / Self.speed)).repeatForever(autoreverses: false)) { offset = -rowWidth }
    }

    private func spoken(_ item: MBTickerItem) -> String {
        if let h = item.headline { return h }
        let dir = item.change > 0.0005 ? "up" : item.change < -0.0005 ? "down" : "unchanged"
        let amount = item.currency.map { $0.tidyDisplay(item.value) } ?? Self.plain(item.value, item.decimals) + item.unit
        return "\(item.label) \(amount), \(dir) \(Self.plain(abs(item.change), 1)) percent"
    }

    private static func plain(_ v: Double, _ decimals: Int) -> String {
        v.formatted(.number.precision(.fractionLength(decimals)))
    }

    private static func signed(_ v: Double) -> String {
        (v > 0.0005 ? "+" : v < -0.0005 ? "\u{2212}" : "") + plain(abs(v), 1) + "%"
    }
}
