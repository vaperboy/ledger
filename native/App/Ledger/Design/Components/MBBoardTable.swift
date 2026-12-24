import SwiftUI
import Employees
import Countries

struct MBBoardSeat: Equatable, Identifiable {
    enum Vote: Equatable { case none, yes, no, away }

    let id: String
    var name: String
    var title: String
    var percent: Double
    var face: FaceKey?
    var isYou: Bool
    var isChair: Bool
    var isOpen: Bool
    var vote: Vote
    var mood: Double?
}

struct MBDividendSplit: Equatable {
    var total: Double
    var currencyCode: String
    var shares: [String: Double]
    var week: Int
}

struct MBBoardTableSummary: Equatable {
    var seats: [MBBoardSeat]
    var yesPercent: Double
    var showsTally: Bool
    var seal: String?
    var dividend: MBDividendSplit?
    var spoken: String
    var stake: Double? = nil
}

struct MBBoardTallyBar: View, Equatable {
    var yesPercent: Double
    var noPercent: Double

    var body: some View {
        VStack(spacing: 2) {
            GeometryReader { geo in
                let w = geo.size.width
                ZStack(alignment: .leading) {
                    Capsule().fill(MBInk(MB.well))
                    Capsule().fill(MBInk(MB.litBrass))
                        .frame(width: w * max(0, min(1, yesPercent / 100)))
                    Capsule().fill(MBInk(MB.inkFaint))
                        .frame(width: w * max(0, min(1, noPercent / 100)))
                        .frame(maxWidth: .infinity, alignment: .trailing)
                    Rectangle().fill(MBInk(MB.ink))
                        .frame(width: 2, height: 14)
                        .position(x: w / 2, y: 4)
                }
            }
            .frame(height: 8)
            .animation(MBMotion.gauge, value: yesPercent)
            .animation(MBMotion.gauge, value: noPercent)
            Text("50%").mbText(.micro, color: MB.inkFaint)
                .padding(.top, 8)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Vote")
        .accessibilityValue("\(Figures.percentPoints(max(0, min(100, yesPercent)), decimals: 0)) yes")
    }
}

struct MBBoardTable: View, Equatable {
    static let seatStep = 0.22
    static let sealDelay = 0.3
    static let travel = 0.42
    static let labelStep = 0.06

    var summary: MBBoardTableSummary
    var namespace: Namespace.ID
    var onSeat: (MBBoardSeat) -> Void = { _ in }

    @Environment(GameStore.self) private var store
    @Environment(\.mbMotion) private var motion
    @State private var width: CGFloat = 320
    @State private var launched: Set<String> = []
    @State private var landed: Set<String> = []
    @State private var centreTotal: Double = 0
    @State private var showsCentre = false

    static func == (l: MBBoardTable, r: MBBoardTable) -> Bool { l.summary == r.summary }

    static func resolveOrder(_ seats: [MBBoardSeat]) -> [String] {
        let present = seats.filter { !$0.isOpen && ($0.isYou || $0.percent > 0) }
        let you = present.filter { $0.isYou }
        let rest = present.filter { !$0.isYou }.sorted { $0.percent > $1.percent }
        return (you + rest).map { $0.id }
    }

    private static func portraitSize(_ percent: Double) -> MBPortrait.Size {
        if percent <= 5 { return .xs }
        if percent <= 20 { return .s }
        if percent <= 50 { return .m }
        return .l
    }

    private struct Placement: Identifiable {
        var seat: MBBoardSeat
        var point: CGPoint
        var id: String { seat.id }
    }

    private var tableWidth: CGFloat { 0.52 * width }
    private var tableHeight: CGFloat { 0.26 * width }
    private var ringX: CGFloat { 0.4 * width }
    private var ringY: CGFloat { 0.28 * width }
    private var centreY: CGFloat { ringY + 20 }

    private var overflow: Int { max(0, summary.seats.filter { !$0.isYou }.count - 8) }

    private var placements: [Placement] {
        let you = summary.seats.first { $0.isYou }
        let rest = Array(summary.seats.filter { !$0.isYou }.prefix(8))
        var out: [Placement] = []
        func point(_ degrees: Double, _ seat: MBBoardSeat) -> CGPoint {
            let a = degrees * .pi / 180
            let half: CGFloat = seat.isOpen ? 14 : MBBoardTable.portraitSize(seat.percent).rawValue / 2
            let x = width / 2 + ringX * CGFloat(cos(a))
            return CGPoint(x: min(max(x, half + 2), width - half - 2), y: centreY + ringY * CGFloat(sin(a)))
        }
        if let you { out.append(Placement(seat: you, point: point(90, you))) }
        for (k, seat) in rest.enumerated() {
            let degrees = 90 + Double(k + 1) * 360 / Double(rest.count + 1)
            out.append(Placement(seat: seat, point: point(degrees, seat)))
        }
        return out
    }

    private var noPercent: Double {
        summary.seats.filter { $0.vote == .no }.reduce(0) { $0 + $1.percent }
    }

    private var currency: Currency? {
        guard let code = summary.dividend?.currencyCode, let e = store.engine else { return nil }
        return ExchangeLive.currency(code, e)
    }

    var body: some View {
        VStack(spacing: MB.Space.m) {
            ZStack {
                Canvas { ctx, size in
                    let rect = CGRect(x: (size.width - tableWidth) / 2, y: centreY - tableHeight / 2, width: tableWidth, height: tableHeight)
                    let path = Path(roundedRect: rect, cornerRadius: tableHeight / 2)
                    ctx.fill(path, with: .radialGradient(
                        Gradient(colors: [Color(hex: 0x2A2118), Color(hex: 0x14100C)]),
                        center: CGPoint(x: rect.midX, y: rect.midY), startRadius: 0, endRadius: tableWidth / 2))
                    ctx.stroke(Path(roundedRect: rect.insetBy(dx: 4, dy: 4), cornerRadius: tableHeight / 2 - 4), with: .color(MB.cardGlow), lineWidth: 6)
                    ctx.stroke(path, with: .style(MB.brassEdge), lineWidth: 2)
                }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
                centre
                ForEach(placements) { p in
                    seatView(p.seat)
                        .position(x: p.point.x, y: p.point.y + 16)
                        .transition(.opacity)
                }
                if overflow > 0 {
                    MBPortrait(face: nil, mood: nil, size: .xs, label: "\(overflow) more owners", ring: .none, count: overflow)
                        .position(x: width / 2, y: centreY - ringY)
                }
            }
            .frame(height: 2 * ringY + 100)
            if summary.showsTally {
                MBBoardTallyBar(yesPercent: summary.yesPercent, noPercent: noPercent)
            }
        }
        .animation(MBMotion.enter, value: summary.seats.map { $0.id })
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = max(240, $0) }
        .onChange(of: summary.dividend) { old, new in
            if old == nil, let new { start(new) }
            if new == nil { reset() }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(summary.spoken)
    }

    @ViewBuilder private var centre: some View {
        ZStack {
            if let seal = summary.seal {
                MBSeal(text: seal, feel: nil, cue: nil)
                    .mbSealLand(true)
                    .transition(.opacity)
            } else if showsCentre, let cur = currency {
                MBRollingFigure(value: centreTotal, currency: cur, role: .cardFigure, kind: .amount, start: .previous, feedback: false)
                    .transition(.opacity)
            } else if let stake = summary.stake {
                VStack(spacing: 0) {
                    Text("Your vote").mbText(.micro, color: MB.inkSoft)
                    Text(Figures.percentPoints(stake, decimals: 0)).mbText(.cardFigure, color: MB.ink)
                }
                .transition(.opacity)
            }
        }
        .position(x: width / 2, y: centreY)
    }

    private func ring(_ seat: MBBoardSeat) -> MBPortrait.Ring { seat.vote == .none ? .mood : .none }

    private func seatView(_ seat: MBBoardSeat) -> some View {
        VStack(spacing: 2) {
            if seat.isOpen {
                Circle()
                    .strokeBorder(MBInk(MB.hair), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                    .frame(width: 28, height: 28)
                    .overlay { MBIconView(.person, size: MB.Icon.s, color: MB.inkFaint) }
            } else {
                MBPortrait(face: seat.face.map { MBArtKey.face($0.string) }, name: seat.name, mood: seat.mood,
                           size: Self.portraitSize(seat.percent), label: seat.name, ring: ring(seat))
                    .overlay { voteRing(seat) }
                    .opacity(seat.vote == .away ? 0.35 : 1)
                    .matchedGeometryEffect(id: seat.id, in: namespace)
                    .animation(MBMotion.gauge, value: seat.vote)
            }
            Text(seat.isOpen ? "Open seat" : seat.name).mbText(.micro, color: MB.inkSoft).lineLimit(1)
                .frame(maxWidth: 76)
            if !seat.isOpen {
                Text("\(Figures.percentPoints(seat.percent, decimals: 0))").mbText(.micro, color: MB.inkFaint).monospacedDigit()
                dividendLine(seat)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { onSeat(seat) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken(seat))
        .accessibilityAddTraits(.isButton)
    }

    @ViewBuilder private func voteRing(_ seat: MBBoardSeat) -> some View {
        switch seat.vote {
        case .yes:
            Circle().strokeBorder(MBInk(MB.brassHi), lineWidth: MB.Stroke.rim).shadow(color: MB.glowHot, radius: 6)
        case .no:
            Circle().strokeBorder(MBInk(MB.inkFaint), lineWidth: MB.Stroke.rim)
        default:
            EmptyView()
        }
    }

    @ViewBuilder private func dividendLine(_ seat: MBBoardSeat) -> some View {
        if let d = summary.dividend, let amount = d.shares[seat.id], amount > 0, let cur = currency {
            ZStack {
                if launched.contains(seat.id) && !landed.contains(seat.id) {
                    Text("+" + cur.compact(amount)).mbText(.smallFigure, color: MB.gain)
                        .transition(.opacity)
                }
                if landed.contains(seat.id) {
                    MBRollingFigure(value: amount, currency: cur, role: .smallFigure, kind: .change, start: .zero, feedback: false)
                        .transition(.opacity)
                }
            }
            .frame(minHeight: 14)
            .animation(MBMotion.zoom, value: launched)
            .animation(MBMotion.fade, value: landed)
        }
    }

    private func spoken(_ seat: MBBoardSeat) -> String {
        if seat.isOpen { return "Open seat" }
        var s = "\(seat.name), \(Figures.percentPoints(seat.percent, decimals: 0))"
        switch seat.vote {
        case .yes: s += ", voted yes"
        case .no: s += ", voted no"
        case .away: s += ", away"
        case .none: break
        }
        return s
    }

    private func start(_ d: MBDividendSplit) {
        let order = Self.resolveOrder(summary.seats).filter { (d.shares[$0] ?? 0) > 0 }
        centreTotal = d.total
        withAnimation(MBMotion.fade) { showsCentre = true }
        if motion.reduceMotion {
            withAnimation(MBMotion.fade) {
                landed = Set(order)
                showsCentre = false
            }
            return
        }
        let pace = TestHooks.shared.slow
        for (k, id) in order.enumerated() {
            let leave = Double(k) * Self.labelStep
            DispatchQueue.main.asyncAfter(deadline: .now() + leave * pace) {
                launched.insert(id)
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + (leave + Self.travel) * pace) {
                landed.insert(id)
                withAnimation(MBMotion.roll) { centreTotal = max(0, centreTotal - (d.shares[id] ?? 0)) }
                if k == 0 { firstLanding(d) }
                if k == order.count - 1 { withAnimation(MBMotion.fade) { showsCentre = false } }
            }
        }
    }

    private func firstLanding(_ d: MBDividendSplit) {
        guard let mine = summary.seats.first(where: { $0.isYou }), let amount = d.shares[mine.id],
              let size = MBMoneySize.of(change: amount, netWorthBefore: max(1, d.total * 10)) else { return }
        MBHaptics.play(.moneyIn(size))
        MBSound.play(.coinIn(size))
    }

    private func reset() {
        launched = []
        landed = []
        centreTotal = 0
        showsCentre = false
    }
}
