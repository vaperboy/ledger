import SwiftUI

struct MBOrb: View {
    static let size: CGFloat = 52
    static let raise: CGFloat = 20

    let raised: Double
    let icon: MBIcon
    let homeInk: Color
    let ink: Color

    var body: some View {
        ZStack {
            MBIconView(.home, size: 22, color: homeInk)
                .rotationEffect(.degrees(-50 * raised))
                .scaleEffect(1 - 0.5 * raised)
                .opacity(1 - raised)
            MBIconView(icon, size: 24, color: ink)
                .rotationEffect(.degrees(50 * (1 - raised)))
                .scaleEffect(0.5 + 0.5 * raised)
                .opacity(raised)
        }
        .frame(width: 24, height: 24)
    }
}

struct MBOrbDial: View {
    static let diameter: CGFloat = 62

    let value: Double
    let colour: Color
    var segments: Int = 7

    var body: some View {
        let n: Int = max(segments, 1)
        let clamped: Double = value.isFinite ? min(max(value, 0), 1) : 0
        let gap: Double = 0.012
        ZStack {
            ForEach(0..<n, id: \.self) { (i: Int) in
                let start: Double = Double(i) / Double(n) + gap
                let end: Double = Double(i + 1) / Double(n) - gap
                let filled: Double = min(max(clamped * Double(n) - Double(i), 0), 1)
                Circle().trim(from: start, to: end)
                    .stroke(colour.opacity(0.25), style: StrokeStyle(lineWidth: 3, lineCap: .round))
                Circle().trim(from: start, to: start + (end - start) * filled)
                    .stroke(colour, style: StrokeStyle(lineWidth: 3, lineCap: .round))
            }
        }
        .rotationEffect(.degrees(-90))
        .frame(width: Self.diameter, height: Self.diameter)
        .accessibilityHidden(true)
    }
}

struct MBOrbSpinner: View {
    let colour: Color
    @Environment(\.ledgerReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion)) { (context: TimelineViewDefaultContext) in
            let turn: Double = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1.1) / 1.1
            Circle().trim(from: 0, to: 0.28)
                .stroke(colour, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                .rotationEffect(.degrees(reduceMotion ? -90 : turn * 360 - 90))
        }
        .frame(width: MBOrb.size - 12, height: MBOrb.size - 12)
        .accessibilityHidden(true)
    }
}
