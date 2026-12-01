import SwiftUI

struct NextDayBar: View, Equatable {
    @Environment(GameStore.self) private var store
    let summary: NextDayBarSummary
    let turning: Bool
    let holding: Bool
    let dialProgress: Double
    @State private var glow = false

    static let height: CGFloat = 44
    static let bottomOffset: CGFloat = 76

    nonisolated static func == (a: NextDayBar, b: NextDayBar) -> Bool {
        a.summary == b.summary && a.turning == b.turning && a.holding == b.holding && a.dialProgress == b.dialProgress
    }

    private var title: String { holding ? "Closing the books" : summary.title }
    private var current: Int { max(1, min(7, summary.day)) }

    var body: some View {
        Button(action: tap) {
            HStack(spacing: MB.Space.m) {
                dial
                VStack(alignment: .leading, spacing: 0) {
                    Text(title).mbText(.buttonL, color: MB.brass).lineLimit(1)
                    caption
                }
                Spacer(minLength: MB.Space.s)
                dots
                Circle()
                    .strokeBorder(MB.brass, lineWidth: 1.5)
                    .frame(width: 28, height: 28)
                    .overlay { MBIconView(.arrowRight, size: 14, color: MB.brass) }
            }
        }
        .buttonStyle(MBPrimaryButtonStyle(size: .large))
        .brightness(holding && glow ? 0.07 : 0)
        .animation(holding && !ProcessInfo.processInfo.isLowPowerModeEnabled ? .easeInOut(duration: 0.6).repeatForever(autoreverses: true) : .default, value: glow)
        .onChange(of: holding) { _, on in glow = on }
        .disabled(turning || summary.gameOver)
        .opacity(summary.gameOver ? 0.4 : 1)
        .coachAnchor(.nextDay)
        .accessibilityLabel(summary.title)
        .accessibilityValue(summary.subtitle + (summary.warning.map { ". " + $0 } ?? ""))
        .accessibilityIdentifier("next-day")
    }

    @ViewBuilder private var caption: some View {
        if let warning = summary.warning {
            HStack(spacing: MB.Space.xs) {
                Circle().fill(MB.caution).frame(width: 6, height: 6)
                Text(warning).mbText(.caption, color: MB.inkSoft).lineLimit(1)
            }
        } else {
            Text(summary.subtitle).mbText(.caption, color: MB.inkSoft).contentTransition(.numericText()).lineLimit(1)
        }
    }

    private var dial: some View {
        ZStack {
            Circle().fill(MB.onGoldTop).frame(width: 32, height: 32)
            MBRingGauge(value: (Double(current - 1) + dialProgress) / 7, label: "Day \(current) of 7", tone: .brass, size: .s28, style: .segments(7))
            MBIconView(.play, size: 14, color: MB.brass)
        }
        .frame(width: 32, height: 32)
    }

    private var dots: some View {
        HStack(spacing: 4) {
            ForEach(1...7, id: \.self) { (i: Int) in
                Circle()
                    .fill(i <= current ? MB.brass : MB.brass.opacity(0.25))
                    .frame(width: 6, height: 6)
                    .overlay { if i == current { Circle().strokeBorder(MB.brass, lineWidth: 1.5).frame(width: 10, height: 10) } }
            }
        }
        .accessibilityHidden(true)
    }

    private func tap() {
        if summary.gameOver { return }
        if let id = summary.blockingID {
            if HomeTurn.decisionShown(id) {
                HomeScrollTarget.shared.request = "decision.\(id)"
            } else {
                store.openApp(.inbox, request: .message(id))
            }
            return
        }
        store.nextDay()
        if !store.isDayTurning {
            MBHaptics.play(.refuse)
            MBSound.play(.refuse)
        }
    }
}

struct DayChip: Equatable, Identifiable {
    var id: UUID
    var day: Int
    var netWorthChange: Double
    var cashChange: Double
    var profit: Double? = nil
}
