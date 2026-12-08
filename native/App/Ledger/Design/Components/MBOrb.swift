import SwiftUI

struct MBOrb: View {
    static let size: CGFloat = 60
    static let raise: CGFloat = 24

    let icon: MBIcon
    let title: String
    var ring: Double? = nil
    var segments: Int = 7
    var badge: Int = 0
    var busy: Bool = false
    let action: () -> Void

    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.ledgerReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: action) {
            VStack(spacing: 3) {
                disc
                if !type.isAccessibilitySize {
                    Text(title)
                        .mbText(.micro, color: MB.brass)
                        .fontWeight(.bold)
                        .lineLimit(1)
                        .fixedSize()
                        .dynamicTypeSize(...DynamicTypeSize.xLarge)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(MBScalePressStyle(scale: 0.93))
        .accessibilityShowsLargeContentViewer {
            MBIconView(icon, size: 22, color: MB.brass)
            Text(title)
        }
    }

    private var disc: some View {
        ZStack {
            Circle().fill(MB.orbFace)
            Circle().strokeBorder(MB.orbRim, lineWidth: 1.2)
            if busy { spinner } else if let ring { dial(ring) }
            MBIconView(busy ? .hourglass : icon, size: 22, color: MB.orbFill)
        }
        .frame(width: Self.size, height: Self.size)
        .mbLift(.action)
        .overlay(alignment: .topTrailing) {
            if badge > 0 {
                if type.isAccessibilitySize {
                    Circle().fill(MB.badge).frame(width: 10, height: 10).mbCornerPin(Self.size * 0.15)
                } else {
                    MBBadge(count: badge).mbCornerPin(Self.size * 0.15)
                }
            }
        }
    }

    private var spinner: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion)) { (context: TimelineViewDefaultContext) in
            let turn: Double = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1.1) / 1.1
            ZStack {
                Circle().stroke(MB.orbTrack, lineWidth: 3)
                Circle().trim(from: 0, to: 0.28)
                    .stroke(MB.orbFill, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                    .rotationEffect(.degrees(reduceMotion ? 0 : turn * 360))
            }
            .rotationEffect(.degrees(-90))
            .padding(6)
        }
        .accessibilityHidden(true)
    }

    private func dial(_ value: Double) -> some View {
        let n = max(segments, 1)
        let clamped = value.isFinite ? min(max(value, 0), 1) : 0
        let gap = 0.012
        return ZStack {
            ForEach(0..<n, id: \.self) { (i: Int) in
                let start = Double(i) / Double(n) + gap
                let end = Double(i + 1) / Double(n) - gap
                let filled = min(max(clamped * Double(n) - Double(i), 0), 1)
                Circle().trim(from: start, to: end)
                    .stroke(MB.orbTrack, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                Circle().trim(from: start, to: start + (end - start) * filled)
                    .stroke(MB.orbFill, style: StrokeStyle(lineWidth: 3, lineCap: .round))
            }
        }
        .rotationEffect(.degrees(-90))
        .padding(6)
        .accessibilityHidden(true)
    }
}
