import SwiftUI
import QuartzCore
import Countries

struct MBPayTalk: View {
    let track: MBPayTrackModel
    let onChange: (Double) -> Void

    @State private var offer: Double
    @State private var lastStep: CFTimeInterval = 0
    @State private var nearMark: Int?

    private let disc: CGFloat = 20

    init(track: MBPayTrackModel, onChange: @escaping (Double) -> Void) {
        self.track = track
        self.onChange = onChange
        _offer = State(initialValue: track.yourOffer)
    }

    private var span: Double { max(track.range.upperBound - track.range.lowerBound, .leastNonzeroMagnitude) }
    private func fraction(_ v: Double) -> Double { min(max((v - track.range.lowerBound) / span, 0), 1) }
    private func text(_ v: Double) -> String {
        if track.asPercent == true { return NumberStyle.home.percent(v) + " a year" }
        return track.currency + NumberStyle.home.grouped(v)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            HStack(alignment: .top) {
                figure("Their ask", track.theirAsk, .leading)
                Spacer(minLength: MB.Space.s)
                Text(text(abs(track.theirAsk - offer)))
                    .mbText(.caption, color: MB.inkSoft)
                    .accessibilityLabel("Gap \(text(abs(track.theirAsk - offer)))")
                Spacer(minLength: MB.Space.s)
                figure("Your offer", offer, .trailing)
            }
            GeometryReader { geo in
                let usable = max(geo.size.width - disc, 1)
                ZStack(alignment: .leading) {
                    Capsule().fill(MB.well).frame(height: 6)
                        .overlay(Capsule().strokeBorder(MB.hair, lineWidth: MB.Stroke.hair))
                    ForEach(track.marks, id: \.label) { (mark: MBPayTrackModel.Mark) in
                        Rectangle().fill(MB.inkFaint).frame(width: 1, height: 12)
                            .offset(x: usable * fraction(mark.value) + disc / 2)
                    }
                    Circle().fill(MB.ground).frame(width: disc, height: disc)
                        .overlay(Circle().strokeBorder(MB.brass, lineWidth: 2))
                        .offset(x: usable * fraction(offer))
                }
                .frame(height: disc)
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0).onChanged { (drag: DragGesture.Value) -> Void in
                    let f = min(max((drag.location.x - disc / 2) / usable, 0), 1)
                    move(to: track.range.lowerBound + span * Double(f))
                })
            }
            .frame(height: disc)
            if !track.marks.isEmpty {
                HStack {
                    ForEach(track.marks, id: \.label) { (mark: MBPayTrackModel.Mark) in
                        Text("\(mark.label) \(text(mark.value))").mbText(.micro, color: MB.inkFaint)
                        if mark.label != track.marks.last?.label { Spacer(minLength: MB.Space.s) }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard(lift: .flat)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Pay talk. Their ask \(text(track.theirAsk)). Your offer \(text(offer)).")
        .accessibilityAdjustableAction { (direction: AccessibilityAdjustmentDirection) -> Void in
            let step = span / 20
            switch direction {
            case .increment: move(to: offer + step)
            case .decrement: move(to: offer - step)
            @unknown default: break
            }
        }
    }

    private func figure(_ label: String, _ value: Double, _ alignment: HorizontalAlignment) -> some View {
        VStack(alignment: alignment, spacing: 2) {
            Text(label).mbText(.caption, color: MB.inkSoft)
            Text(text(value)).mbText(.cardFigure, color: MB.ink)
        }
    }

    private func move(to raw: Double) {
        let v = min(max(raw, track.range.lowerBound), track.range.upperBound)
        guard v != offer else { return }
        offer = v
        onChange(v)
        let mark = track.marks.firstIndex { abs(fraction($0.value) - fraction(v)) < 0.015 }
        let now = CACurrentMediaTime()
        if let mark, mark != nearMark {
            MBHaptics.play(.detent)
            lastStep = now
        } else if mark == nil, now - lastStep >= 0.05 {
            MBHaptics.play(.step)
            lastStep = now
        }
        nearMark = mark
    }
}
