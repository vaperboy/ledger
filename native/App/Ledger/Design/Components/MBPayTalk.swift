import SwiftUI
import QuartzCore
import Countries

extension MBPayTrackModel {
    var leftLabel: String { theirAsk == nil ? (marks.first?.label ?? "Now") : "Their ask" }
    var leftValue: Double { theirAsk ?? marks.first?.value ?? yourOffer }

    func words(_ v: Double) -> String {
        if asPercent == true { return Figures.percent(v) + " a year" }
        return MBMoneyFormat.amount(v, symbol: currency)
    }

    func gapText(offer: Double) -> String {
        let gap: Double = offer - leftValue
        if words(abs(gap)) == words(0) { return "Same" }
        let way: String = gap > 0 ? "more" : "less"
        if asPercent == true { return "\(Figures.percent(abs(gap))) \(way) a year" }
        if gapUnit == "percent" { return "\(Figures.percentPoints(abs(gap), decimals: 0)) \(way) of a week" }
        let unit: String = gapUnit ?? (currency.isEmpty ? "" : "a month")
        return "\(words(abs(gap))) \(way)" + (unit.isEmpty ? "" : " " + unit)
    }
}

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
    private func text(_ v: Double) -> String { track.words(v) }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            HStack(alignment: .top) {
                figure(track.leftLabel, track.leftValue, .leading)
                Spacer(minLength: MB.Space.s)
                Text(track.gapText(offer: offer))
                    .mbText(.caption, color: MB.inkSoft)
                    .multilineTextAlignment(.center)
                Spacer(minLength: MB.Space.s)
                figure("Your offer", offer, .trailing)
            }
            GeometryReader { geo in
                let usable = max(geo.size.width - disc, 1)
                ZStack(alignment: .leading) {
                    Capsule().fill(MBInk(MB.well)).frame(height: 6)
                        .overlay(Capsule().strokeBorder(MBInk(MB.hair), lineWidth: MB.Stroke.hair))
                    ForEach(track.marks, id: \.label) { (mark: MBPayTrackModel.Mark) in
                        Rectangle().fill(MBInk(MB.inkFaint)).frame(width: 1, height: 12)
                            .offset(x: usable * fraction(mark.value) + disc / 2)
                    }
                    Circle().fill(MBInk(MB.ground)).frame(width: disc, height: disc)
                        .overlay(Circle().strokeBorder(MBInk(MB.brass), lineWidth: 2))
                        .offset(x: usable * fraction(offer))
                }
                .frame(height: disc)
                .contentShape(Rectangle())
                .mbHorizontalDrag(onMove: { (x: CGFloat) -> Void in
                    let f = min(max((x - disc / 2) / usable, 0), 1)
                    move(to: track.range.lowerBound + span * Double(f))
                })
            }
            .frame(height: disc)
            if !track.marks.isEmpty, track.theirAsk != nil {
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
        .accessibilityLabel("Pay talk. \(track.leftLabel) \(text(track.leftValue)). Your offer \(text(offer)). \(track.gapText(offer: offer)).")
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
