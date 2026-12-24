import SwiftUI
import GameCore
import Countries
import Events
import Simulation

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
        var segments = [OwnershipBar.Segment(id: "you", label: "You", percent: you, isYou: true)]
        for h in lines { segments.append(OwnershipBar.Segment(id: h.name, label: h.name, percent: h.percent, isYou: false)) }
        return OwnershipSummary(
            youPercent: you,
            segments: segments,
            power: e.ownersPower(companyID: companyID)?.text ?? "",
            votes: Figures.percentPoints(you, decimals: 1),
            otherOwners: Figures.percent((max(0, 100 - you)) / 100, decimals: 1),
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
            summaryCard(s)
            if !live.isEmpty {
                VStack(spacing: 0) {
                    ForEach(live) { h in
                        holderRow(h, cur: cur)
                            .transition(.opacity.combined(with: .offset(x: 24)))
                    }
                }
                .animation(MBMotion.exit, value: live.map { $0.name })
                .mbCard()
            }
        }
        .mbConfirm($pending)
    }

    private func summaryCard(_ s: OwnershipSummary) -> some View {
        let bought: Double = s.holders.filter { gone.contains($0.name) }.reduce(0) { $0 + $1.percent }
        let youPercent: Double = s.youPercent + bought
        var parts: [OwnerPart] = [OwnerPart(id: "you", name: "You", percent: youPercent)]
        parts += s.holders.filter { !gone.contains($0.name) }.map { (h: OwnershipSummary.HolderLine) -> OwnerPart in
            OwnerPart(id: h.name, name: h.name, percent: h.percent)
        }
        return VStack(alignment: .leading, spacing: MB.Space.m) {
            Text("\(company.name) \u{00B7} 100 squares, 100%").mbText(.cardTitle, color: MB.ink).fixedSize(horizontal: false, vertical: true)
            OwnerSquares(parts: parts, accent: MB.brass, highlight: highlight)
                .animation(MBMotion.roll.delay(MBMotion.long), value: youPercent)
            if s.holders.isEmpty {
                Text("You are the only owner.").mbText(.caption, color: MB.inkSoft)
                    .accessibilityIdentifier("empty-owners")
            } else {
                Text(s.power).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                VStack(spacing: 0) {
                    MBRow(title: "Your votes") { Text(s.votes).mbText(.rowFigure, color: MB.inkBright).monospacedDigit() }
                    MBHairline()
                    MBRow(title: "Other owners") { Text(s.otherOwners).mbText(.rowFigure, color: MB.inkBright).monospacedDigit() }
                    MBHairline()
                    MBRow(title: "Board seats") { Text("\(s.boardSeats)").mbText(.rowFigure, color: MB.inkBright).monospacedDigit() }
                }
            }
        }
        .mbCard()
    }

    private func holderRow(_ h: OwnershipSummary.HolderLine, cur: Currency) -> some View {
        let id = company.id
        return VStack(alignment: .leading, spacing: 0) {
            MBRow(title: h.name, subtitle: "\(h.profileWord) \u{00B7} \(h.moodWord)", leading: {
                let glyph = EmpireBuyerGlyph.icon(forBuyer: h.name)
                if glyph != .person {
                    MBIconView(glyph, size: 18, color: MB.brass)
                        .mbSlotWell(radius: MB.Radius.slot)
                } else {
                    MBPortrait(face: nil, name: h.name, mood: nil, size: .s, label: h.name, ring: .none)
                }
            }, trailing: {
                HStack(spacing: MB.Space.s) {
                    if h.boardSeat { MBStatusPill(text: "Board seat", state: .ok) }
                    Text(Figures.percentPoints(h.percent, decimals: 1)).mbText(.rowFigure, color: MB.inkBright).monospacedDigit()
                }
            })
            if let p = h.buyBackPrice {
                Button("Buy back for " + cur.compact(p)) {
                    pending = PendingAction(title: "Buy back \(h.name)'s \(Figures.percentPoints(h.percent, decimals: 1))?", message: "\(cur.amount(p)) from your own cash. Their votes and dividends come back to you.", button: "Buy back", amount: p, currency: cur) {
                        let ok = store.act { $0.buyBackStake(companyID: id, holder: h.name) } ?? false
                        guard ok else {
                            MBHaptics.play(.refuse)
                            store.show("Not enough cash, or they will not sell now.", tone: "warn")
                            return
                        }
                        MBHaptics.play(.sealThud)
                        MBSound.play(.stamp)
                        highlight = "you"
                        withAnimation(MBMotion.gauge.delay(MBMotion.quick)) { _ = gone.insert(h.name) }
                        store.show("You bought back \(h.name)'s \(Figures.percentPoints(h.percent, decimals: 0)).", tone: "good")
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
