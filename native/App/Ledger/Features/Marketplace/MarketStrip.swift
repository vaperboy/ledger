import SwiftUI

struct MarketStripRead: Equatable, Sendable {
    var price: Double
    var phrase: String
    var source: String
    var low: Double? = nil
    var high: Double? = nil
    var bandLow: Double? = nil
    var bandHigh: Double? = nil
    var yours: Double? = nil
    var yoursLabel: String = "Your price"
    var change: String? = nil
}

struct MarketStrip: View {
    var read: MarketStripRead
    var money: (Double) -> String

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            HStack(spacing: MB.Space.xs) {
                MBIconView(.chartUp, size: MB.Icon.s, color: MB.brass)
                Text("Market price right now").mbText(.caption, color: MB.brass)
                Spacer(minLength: MB.Space.s)
                if let change = read.change { Text(change).mbText(.caption, color: MB.ink) }
            }
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
                    figure
                    phrase.lineLimit(1)
                }
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    figure
                    phrase.fixedSize(horizontal: false, vertical: true)
                }
            }
            if let low = read.low, let high = read.high {
                MarketStripBar(low: min(low, read.yours ?? low), high: max(high, read.yours ?? high),
                               bandLow: read.bandLow ?? low, bandHigh: read.bandHigh ?? high, mark: read.yours ?? read.price)
                HStack(spacing: MB.Space.s) {
                    Text(money(min(low, read.yours ?? low))).mbText(.micro, color: MB.inkSoft)
                    Spacer(minLength: MB.Space.xs)
                    if read.yours != nil { Text(read.yoursLabel).mbText(.micro, color: MB.inkSoft) }
                    Spacer(minLength: MB.Space.xs)
                    Text(money(max(high, read.yours ?? high))).mbText(.micro, color: MB.inkSoft)
                }
            }
            MBHairline()
            Text(read.source).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbWell()
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("average-price-now")
    }

    private var figure: some View {
        Text(money(read.price)).mbText(.screenTitle).lineLimit(1).minimumScaleFactor(0.6)
    }

    private var phrase: some View {
        Text(read.phrase).mbText(.caption, color: MB.inkSoft)
    }
}

struct MarketStripBar: View {
    var low: Double
    var high: Double
    var bandLow: Double
    var bandHigh: Double
    var mark: Double

    var body: some View {
        GeometryReader { (g: GeometryProxy) in
            ZStack(alignment: .leading) {
                Capsule().fill(MBInk(MB.hairStrong)).frame(height: 6)
                Capsule().fill(MBInk(MB.brass)).opacity(0.55)
                    .frame(width: max(6, at(bandHigh, g.size.width) - at(bandLow, g.size.width)), height: 6)
                    .offset(x: at(bandLow, g.size.width))
                Capsule().fill(MBInk(MB.ink)).frame(width: 4, height: 16)
                    .offset(x: min(max(at(mark, g.size.width) - 2, 0), max(g.size.width - 4, 0)))
            }
            .frame(height: 16)
        }
        .frame(height: 16)
        .accessibilityHidden(true)
    }

    private func at(_ value: Double, _ width: CGFloat) -> CGFloat {
        guard high > low else { return width / 2 }
        return CGFloat(min(max((value - low) / (high - low), 0), 1)) * width
    }
}
