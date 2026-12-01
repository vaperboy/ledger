import SwiftUI

struct MBBoardSeat: Identifiable, Equatable, Sendable {
    var id: String
    var name: String
    var percent: Double
    var mood: Double?
    var isYou = false
}

struct MBDividendSplit: Equatable, Sendable {
    struct Share: Equatable, Sendable {
        var seatID: String
        var amount: Double
        var text: String
    }
    var week: Int
    var total: Double
    var totalText: String
    var shares: [Share]
}

struct MBBoardTableSummary: ScreenSummary {
    var seats: [MBBoardSeat]
}

struct MBBoardTable: View {
    let summary: MBBoardTableSummary
    @Binding var dividend: MBDividendSplit?
    var scale: CGFloat = 1
    @State private var launched = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private func size(_ percent: Double) -> MBPortrait.Size {
        if percent <= 5 { return .xs }
        if percent <= 20 { return .s }
        if percent <= 50 { return .m }
        return .l
    }

    private func point(_ index: Int, w: CGFloat, h: CGFloat) -> CGPoint {
        let cx = w / 2
        let cy = h / 2
        if summary.seats[index].isYou { return CGPoint(x: cx, y: cy + h * 0.46) }
        let others = summary.seats.enumerated().filter { !$0.element.isYou }.map { $0.offset }
        let k = Double(others.firstIndex(of: index) ?? 0)
        let n = Double(others.count)
        let theta = Double.pi - Double.pi * (k + 1) / (n + 1)
        return CGPoint(x: cx + CGFloat(cos(theta)) * w * 0.43, y: cy - CGFloat(sin(theta)) * h * 0.46)
    }

    private var slide: Animation { reduceMotion ? .easeInOut(duration: 0.15) : MBMotion.zoom }

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = w * 0.62
            ZStack {
                RoundedRectangle(cornerRadius: 48, style: .continuous)
                    .fill(Color(hex: 0x1E1812))
                    .overlay(RoundedRectangle(cornerRadius: 48, style: .continuous).stroke(MB.brass.opacity(0.6), lineWidth: 2))
                    .frame(width: w * 0.86, height: w * 0.5)
                    .position(x: w / 2, y: h / 2)
                ForEach(Array(summary.seats.enumerated()), id: \.element.id) { n, seat in
                    MBPortrait(face: nil, name: seat.name, mood: seat.mood, size: size(seat.percent), label: seat.name)
                        .position(point(n, w: w, h: h))
                }
                if let split = dividend {
                    Text(split.totalText)
                        .mbText(.cardFigure, color: MB.brassHi)
                        .position(x: w / 2, y: h / 2)
                        .opacity(launched ? 0 : 1)
                        .animation(slide, value: launched)
                    ForEach(Array(split.shares.enumerated()), id: \.element.seatID) { n, share in
                        if let index = summary.seats.firstIndex(where: { $0.id == share.seatID }) {
                            let target = point(index, w: w, h: h)
                            Text(share.text)
                                .mbText(.rowFigure, color: MB.brassHi)
                                .monospacedDigit()
                                .position(x: reduceMotion || launched ? target.x : w / 2, y: reduceMotion || launched ? target.y : h / 2)
                                .opacity(launched ? 1 : 0)
                                .animation(slide.delay(reduceMotion ? 0 : 0.06 * Double(n)), value: launched)
                        }
                    }
                }
            }
            .frame(width: w, height: h)
        }
        .aspectRatio(1 / 0.62, contentMode: .fit)
        .scaleEffect(scale)
        .frame(maxWidth: .infinity)
        .onChange(of: dividend) { _, new in
            var t = Transaction()
            t.disablesAnimations = true
            withTransaction(t) { launched = false }
            guard new != nil else { return }
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 60_000_000)
                launched = true
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(summary.seats.map { "\($0.name), \(Int($0.percent.rounded())) percent" }.joined(separator: ". "))
    }
}
