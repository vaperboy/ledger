import SwiftUI
import GameCore
import Countries
import Events
import Simulation

struct OwnershipBar: View {
    struct Segment: Identifiable, Equatable, Sendable {
        var id: String
        var percent: Double
        var rank: Int
    }

    var segments: [Segment]
    var highlight: String? = nil

    private func tint(_ s: Segment) -> Color {
        if s.id == "you" { return MB.brass }
        return [MB.info, MB.inkSoft, MB.inkFaint][s.rank % 3]
    }

    var body: some View {
        GeometryReader { geo in
            HStack(spacing: 2) {
                ForEach(segments) { s in
                    Capsule()
                        .fill(tint(s))
                        .opacity(highlight == nil || highlight == s.id ? 1 : 0.5)
                        .frame(width: max(2, geo.size.width * s.percent / 100))
                }
                Spacer(minLength: 0)
            }
            .animation(MBMotion.gauge, value: segments)
        }
        .frame(height: 8)
        .background(Capsule().fill(MB.well))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Ownership: you \(Int((segments.first?.percent ?? 0).rounded())) percent")
    }
}

struct OwnershipSummary: ScreenSummary {
    struct HolderLine: Identifiable, Equatable, Sendable {
        var id: String { name }
        var name: String
        var percent: Double
        var profileWord: String
        var mood: Double
        var moodWord: String
        var boardSeat: Bool
        var buyBackPrice: Double?
    }

    var youPercent: Double
    var segments: [OwnershipBar.Segment]
    var power: String
    var votes: String
    var otherOwners: String
    var boardSeats: Int
    var shareCount: Int
    var holders: [HolderLine]

    static func make(_ e: GameEngine, companyID: Int) -> OwnershipSummary {
        let you = e.state.company(companyID)?.ownership ?? 100
        let owners = e.owners(companyID: companyID).sorted { $0.pct > $1.pct }
        let table = e.capTable(companyID: companyID)
        let lines = owners.map { h in
            HolderLine(name: h.name, percent: h.pct, profileWord: Shareholders.profileNames[h.profile] ?? "", mood: h.mood / 100, moodWord: h.moodWord, boardSeat: h.boardSeat, buyBackPrice: e.buyBackPrice(companyID: companyID, holder: h.name))
        }
        var segments = [OwnershipBar.Segment(id: "you", percent: you, rank: 0)]
        for (n, h) in lines.enumerated() { segments.append(OwnershipBar.Segment(id: h.name, percent: h.percent, rank: n)) }
        return OwnershipSummary(
            youPercent: you,
            segments: segments,
            power: e.ownersPower(companyID: companyID)?.text ?? "",
            votes: String(format: "%.1f%%", you),
            otherOwners: String(format: "%.1f%%", max(0, 100 - you)),
            boardSeats: lines.filter { $0.boardSeat }.count,
            shareCount: table?.total ?? 0,
            holders: lines
        )
    }
}

struct CompanyOwnershipSection: View {
    @Environment(GameStore.self) var store
    var engine: GameEngine
    var company: Company
    @State private var pending: PendingAction?
    @State private var gone: Set<String> = []
    @State private var highlight: String?

    var body: some View {
        let id = company.id
        let cur = engine.currency(for: company)
        let s = store.summary("ownership.\(id)") { OwnershipSummary.make($0, companyID: id) } ?? OwnershipSummary.make(engine, companyID: id)
        let live = s.holders.filter { !gone.contains($0.name) }
        VStack(alignment: .leading, spacing: MB.Space.l) {
            if s.holders.isEmpty {
                MBEmptyState(drawing: .nothingYet, title: "You are the only owner.")
            } else {
                summaryCard(s)
                VStack(spacing: 0) {
                    ForEach(live) { h in
                        holderRow(h, cur: cur)
                            .transition(.opacity.combined(with: .offset(x: 24)))
                    }
                }
                .animation(MBMotion.exit, value: live.map { $0.name })
                .padding(.horizontal, MB.Space.l)
                .mbCard()
            }
        }
        .mbConfirm($pending)
    }

    private func summaryCard(_ s: OwnershipSummary) -> some View {
        let items = [
            MBGridItem(id: "votes", span: .half, kind: .half, priority: 0),
            MBGridItem(id: "others", span: .half, kind: .half, priority: 1),
            MBGridItem(id: "seats", span: .half, kind: .half, priority: 2)
        ]
        let bought = s.holders.filter { gone.contains($0.name) }.reduce(0) { $0 + $1.percent }
        let youPercent = s.youPercent + bought
        let merged = s.segments.filter { !gone.contains($0.id) }.map { seg in
            seg.id == "you" ? OwnershipBar.Segment(id: "you", percent: youPercent, rank: 0) : seg
        }
        return VStack(alignment: .leading, spacing: MB.Space.m) {
            Text("You own").mbText(.cardTitle, color: MB.ink)
            Text("\(Int(youPercent.rounded()))%")
                .mbText(.bigFigure, color: MB.inkBright)
                .monospacedDigit()
                .contentTransition(.numericText())
                .animation(MBMotion.roll.delay(0.6), value: youPercent)
            OwnershipBar(segments: merged, highlight: highlight)
            Text(s.power).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            MBCardGrid(items: items) { (item: MBGridItem) in
                switch item.id {
                case "votes": tile("Your votes", s.votes)
                case "others": tile("Other owners", s.otherOwners)
                default: tile("Board seats", "\(s.boardSeats)")
                }
            }
        }
        .padding(MB.Space.l)
        .mbCard()
    }

    private func tile(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            Text(label).mbText(.caption, color: MB.inkSoft)
            Text(value).mbText(.rowFigure, color: MB.inkBright).monospacedDigit()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(MB.Space.m)
        .mbWell()
    }

    private func holderRow(_ h: OwnershipSummary.HolderLine, cur: Currency) -> some View {
        let id = company.id
        return VStack(alignment: .leading, spacing: 0) {
            MBRow(title: h.name, subtitle: "\(h.profileWord) \u{00B7} \(h.moodWord)", leading: {
                if EmpireBuyerGlyph.isFund(h.name) {
                    MBIconView(EmpireBuyerGlyph.icon, size: 18, color: MB.brass)
                        .frame(width: 36, height: 36)
                        .mbWell()
                } else {
                    MBPortrait(face: nil, name: h.name, mood: h.mood, size: .s, label: h.name)
                }
            }, trailing: {
                HStack(spacing: MB.Space.s) {
                    if h.boardSeat { MBStatusPill(text: "Board seat", state: .ok) }
                    Text(String(format: "%.1f%%", h.percent)).mbText(.rowFigure, color: MB.inkBright).monospacedDigit()
                }
            })
            if let p = h.buyBackPrice {
                Button("Buy back for " + cur.tidyShort(p)) {
                    pending = PendingAction(title: "Buy back \(h.name)'s \(String(format: "%.1f", h.percent))%?", message: "\(cur.tidyDisplay(p)) from your own cash. Their votes and dividends come back to you.", button: "Buy back", amount: p, currency: cur) {
                        let ok = store.act { $0.buyBackStake(companyID: id, holder: h.name) } ?? false
                        guard ok else {
                            MBHaptics.play(.refuse)
                            store.show("Not enough cash, or they will not sell now.", tone: "warn")
                            return
                        }
                        MBHaptics.play(.sealThud)
                        MBSound.play(.stamp)
                        highlight = "you"
                        withAnimation(MBMotion.gauge.delay(0.15)) { _ = gone.insert(h.name) }
                        store.show("You bought back \(h.name)'s \(Int(h.percent.rounded()))%.", tone: "good")
                        Task { @MainActor in
                            try? await Task.sleep(nanoseconds: 1_200_000_000)
                            highlight = nil
                        }
                    }
                }
                .buttonStyle(MBSecondaryButtonStyle(size: .small))
                .padding(.bottom, MB.Space.m)
            }
        }
    }
}
