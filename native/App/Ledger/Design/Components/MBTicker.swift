import SwiftUI
import Countries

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

    @Environment(\.mbAmbient) private var ambient
    @State private var rowWidth: CGFloat = 0

    var body: some View {
        Group {
            if ambient.isRunning {
                Color.clear
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .overlay(alignment: .leading) {
                        HStack(spacing: 0) {
                            row
                            row
                        }
                        .fixedSize()
                        .mbTickerLoop(rowWidth: rowWidth)
                    }
                    .clipped()
            } else {
                ScrollView(.horizontal) { row }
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
                } label: {
                    cell(item)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, MB.Space.xl / 2)
        .fixedSize()
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { rowWidth = $0 }
    }

    @ViewBuilder private func cell(_ item: MBTickerItem) -> some View {
        HStack(spacing: MB.Space.xs) {
            if let headline = item.headline {
                Circle().fill(MB.info).frame(width: 6, height: 6)
                Text(headline).mbText(.micro, color: MB.inkSoft).lineLimit(1)
            } else {
                Text(item.label).mbText(.micro, color: MB.inkSoft)
                MBRollingFigure(value: item.value, currency: item.currency, role: .smallFigure, kind: .amount,
                                unit: item.unit, decimals: item.decimals)
                MBPill(text: signed(item.change), direction: direction(item.change))
            }
        }
    }

    private func direction(_ change: Double) -> MBPill.Direction {
        change > 0.0005 ? .up : change < -0.0005 ? .down : .flat
    }

    private func signed(_ change: Double) -> String {
        NumberStyle.home.percent(abs(change) < 0.0005 ? 0 : change, signed: true)
    }

    private func spoken(_ item: MBTickerItem) -> String {
        if let headline = item.headline { return headline }
        let figure: String
        if let currency = item.currency {
            figure = MBMoneyFormat.parts(item.value, currency: currency, signed: false, short: false).spoken
        } else {
            figure = NumberStyle.home.number(item.value, decimals: item.decimals) + item.unit
        }
        let percent = NumberStyle.home.number(abs(item.change) * 100, decimals: 1)
        let word = direction(item.change) == .up ? "up \(percent) percent" : direction(item.change) == .down ? "down \(percent) percent" : "unchanged"
        return "\(item.label) \(figure), \(word)"
    }
}
