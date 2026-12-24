import SwiftUI
import GameCore
import Countries
import Events
import Businesses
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
    var power: String
    var boardSeats: Int
    var holders: [HolderLine]
    var value: Double
    var listed: Bool
    var policy: String
    var canInvite: Bool
    var lastEvent: String

    var paysOwners: Bool { !listed && youPercent < 100 && !holders.isEmpty }

    static func make(_ e: GameEngine, companyID: Int) -> OwnershipSummary {
        let you = e.state.company(companyID)?.ownership ?? 100
        let owners = e.owners(companyID: companyID).sorted { $0.pct > $1.pct }
        let lines = owners.map { h in
            HolderLine(name: h.name, percent: h.pct, profileWord: Shareholders.profileNames[h.profile] ?? "", mood: h.mood / 100, moodWord: h.moodWord, boardSeat: h.boardSeat, buyBackPrice: e.buyBackPrice(companyID: companyID, holder: h.name))
        }
        return OwnershipSummary(
            youPercent: you,
            power: e.ownersPower(companyID: companyID)?.text ?? "",
            boardSeats: lines.filter { $0.boardSeat }.count,
            holders: lines,
            value: e.state.company(companyID).map { Valuation.companyValue($0, state: e.state, trades: e.data.catalog) } ?? 0,
            listed: e.isListed(companyID: companyID),
            policy: e.dividendPolicy(companyID: companyID),
            canInvite: e.jvCanStart(companyID: companyID),
            lastEvent: e.shareEvents(companyID: companyID).first.map { (v: ShareEvent) -> String in ShareWords.title(v) } ?? "Nothing yet"
        )
    }
}

enum OwnerBuyBack {
    @MainActor static func ask(store: GameStore, companyID: Int, holder: String, percent: Double, price: Double, currency: Currency, done: @escaping () -> Void) -> PendingAction {
        PendingAction(title: "Buy back \(holder)'s \(Figures.percentPoints(percent, decimals: 1))?", message: "\(currency.amount(price)) from your own cash. Their votes and dividends come back to you.", button: "Buy back", amount: price, currency: currency) {
            let ok = store.act { $0.buyBackStake(companyID: companyID, holder: holder) } ?? false
            guard ok else {
                MBHaptics.play(.refuse)
                store.show("Not enough cash, or they will not sell now.", tone: "warn")
                return
            }
            MBHaptics.play(.sealThud)
            MBSound.play(.stamp)
            done()
            store.show("You bought back \(holder)'s \(Figures.percentPoints(percent, decimals: 0)).", tone: "good")
        }
    }
}

struct OwnerActionRow<Trailing: View>: View {
    var icon: MBIcon
    var title: String
    var detail: String
    var chevron: Bool = true
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        MBRow(title: title, subtitle: detail, chevron: chevron, leading: { MBIconView(icon, size: MB.Icon.m, color: MB.brass) }, trailing: trailing)
    }
}

extension OwnerActionRow where Trailing == EmptyView {
    init(icon: MBIcon, title: String, detail: String, chevron: Bool = true) {
        self.init(icon: icon, title: title, detail: detail, chevron: chevron, trailing: { EmptyView() })
    }
}

struct OwnerInviteRow: View {
    @Environment(GameStore.self) var store
    @Environment(OnlineSession.self) private var online: OnlineSession?
    var companyID: Int
    var title: String
    var detail: String
    @State private var inviteOpen = false

    var body: some View {
        if let online, store.levelOpen(.jointVentures) {
            Button { MBHaptics.play(.tick); inviteOpen = true } label: {
                OwnerActionRow(icon: .personPlus, title: title, detail: detail)
            }
            .buttonStyle(MBRowButtonStyle())
            .accessibilityIdentifier("owners-invite")
            .navigationDestination(isPresented: $inviteOpen) { JVInvitePage(companyID: companyID).environment(store).environment(online) }
        }
    }
}

struct CompanyOwnershipSection: View {
    @Environment(GameStore.self) var store
    var engine: GameEngine
    var company: Company
    var titled: Bool = true
    var open: (OwnerPage) -> Void
    @State private var pending: PendingAction?
    @State private var gone: Set<String> = []
    @State private var highlight: String?

    var body: some View {
        let id = company.id
        let cur = engine.currency(for: company)
        let s = store.summary("ownership.\(id)") { OwnershipSummary.make($0, companyID: id) } ?? OwnershipSummary.make(engine, companyID: id)
        let live = s.holders.filter { !gone.contains($0.name) }
        VStack(alignment: .leading, spacing: MB.Space.m) {
            if titled {
                Text("Owners \u{00B7} \(company.name)").mbText(.cardTitle, color: MB.ink).fixedSize(horizontal: false, vertical: true)
            }
            if live.isEmpty {
                OwnerSoleLine(value: store.compact(s.value))
            } else {
                stakes(s, live: live)
            }
            actions(s, live: live, cur: cur)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbConfirm($pending)
    }

    @ViewBuilder private func stakes(_ s: OwnershipSummary, live: [OwnershipSummary.HolderLine]) -> some View {
        let bought: Double = s.holders.filter { gone.contains($0.name) }.reduce(0) { $0 + $1.percent }
        let youPercent: Double = s.youPercent + bought
        let parts: [OwnerPart] = [OwnerPart(id: "you", name: "You", percent: youPercent)]
            + live.map { (h: OwnershipSummary.HolderLine) -> OwnerPart in OwnerPart(id: h.name, name: h.name, percent: h.percent) }
        let accent: Color = PlayerLook.forBackground(id: PlayerLook.equippedBackgroundID()).accent
        let ring = OwnerRing(parts: parts, accent: accent, highlight: highlight, centre: Figures.percentPoints(youPercent, decimals: 0), caption: "yours")
        let people = VStack(alignment: .leading, spacing: MB.Space.m) {
            OwnerPersonRow(name: "You", isYou: true, colour: OwnerStake.colour(0, accent: accent),
                           line: "\(Figures.percentPoints(youPercent, decimals: 0)), \(store.compact(s.value * youPercent / 100))")
            ForEach(Array(live.enumerated()), id: \.element.id) { (n: Int, h: OwnershipSummary.HolderLine) in
                OwnerPersonRow(name: h.name, isYou: false, colour: OwnerStake.colour(n + 1, accent: accent),
                               line: "\(Figures.percentPoints(h.percent, decimals: 0)), \(store.compact(s.value * h.percent / 100))",
                               detail: detail(h))
                    .transition(.opacity.combined(with: .offset(x: 24)))
            }
        }
        .animation(MBMotion.exit, value: live.map { $0.name })
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .center, spacing: MB.Space.l) { ring; people.frame(minWidth: 170, alignment: .leading) }
            VStack(alignment: .leading, spacing: MB.Space.m) { ring.frame(maxWidth: .infinity); people }
        }
        .animation(MBMotion.gauge, value: highlight)
        Text(s.boardSeats > 0 ? "\(s.power) Board seats: \(s.boardSeats)." : s.power).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
    }

    private func detail(_ h: OwnershipSummary.HolderLine) -> String {
        [h.profileWord, h.moodWord, h.boardSeat ? "board seat" : ""].filter { (t: String) -> Bool in !t.isEmpty }.joined(separator: " \u{00B7} ")
    }

    private func actions(_ s: OwnershipSummary, live: [OwnershipSummary.HolderLine], cur: Currency) -> some View {
        let id: Int = company.id
        return MBRowStack {
            if s.listed {
                link(.exchange(id), icon: .chartUp, title: "On the stock exchange", detail: "Share price and results", identifier: "owners-public")
            }
            if s.paysOwners && !live.isEmpty {
                link(.pay(id), icon: .gift, title: "Pay to owners", detail: DividendWords.headline(s.policy), identifier: "owners-pay")
            }
            link(.sell(id), icon: .handshake, title: "Sell a part", detail: "Keep control above \(Figures.percentPoints(PublicRules.controlAbove, decimals: 0))", identifier: "owners-sell-part")
            ForEach(live.filter { (h: OwnershipSummary.HolderLine) -> Bool in h.buyBackPrice != nil }) { (h: OwnershipSummary.HolderLine) in
                buyRow(h, cur: cur)
            }
            if s.canInvite {
                OwnerInviteRow(companyID: id, title: "Invite a friend", detail: "To own a part")
            }
            link(.history(id), icon: .list, title: "What happened to the shares", detail: s.lastEvent, identifier: "owners-history")
        }
    }

    private func link(_ page: OwnerPage, icon: MBIcon, title: String, detail: String, identifier: String) -> some View {
        Button { MBHaptics.play(.tick); open(page) } label: {
            OwnerActionRow(icon: icon, title: title, detail: detail)
        }
        .buttonStyle(MBRowButtonStyle())
        .accessibilityIdentifier(identifier)
    }

    @ViewBuilder private func buyRow(_ h: OwnershipSummary.HolderLine, cur: Currency) -> some View {
        let id: Int = company.id
        if let p = h.buyBackPrice {
            HStack(spacing: MB.Space.m) {
                OwnerActionRow(icon: .plus, title: "Buy \(h.name) out", detail: "Costs \(cur.compact(p))", chevron: false)
                Button("Buy back") {
                    pending = OwnerBuyBack.ask(store: store, companyID: id, holder: h.name, percent: h.percent, price: p, currency: cur) {
                        highlight = "you"
                        withAnimation(MBMotion.gauge.delay(MBMotion.quick)) { _ = gone.insert(h.name) }
                        Task { @MainActor in
                            try? await Task.sleep(nanoseconds: 1_200_000_000)
                            highlight = nil
                        }
                    }
                }
                .buttonStyle(MBSecondaryButtonStyle(size: .small))
                .accessibilityLabel("Buy back \(h.name) for \(cur.compact(p))")
            }
        }
    }
}

enum ShareWords {
    static func title(_ v: ShareEvent) -> String {
        let part: String = Figures.percentPoints(v.percent, decimals: 1)
        switch v.kind {
        case .invited: return "You offered \(v.name) \(part)"
        case .newShares: return "\(v.name) got \(part) in new shares"
        case .youSold:
            if v.name == PublicCompany.investors { return "You went public with \(part)" }
            return v.amount > 0 ? "You sold \(part) to \(v.name)" : "You gave \(v.name) \(part)"
        case .holderSold: return "\(v.from) sold \(part) to \(v.name)"
        case .boughtBack: return "You bought \(part) back from \(v.name)"
        case .companySold: return "The company was sold to \(v.name)"
        }
    }

    static func date(week: Int, day: Int) -> String {
        let d: GameCalendar.Date = GameCalendar.date(week: week, dayOffset: day)
        return "\(d.day) \(GameCalendar.monthNames[d.month]) \(d.year)"
    }
}

struct ShareHistoryPage: View {
    @Environment(GameStore.self) var store
    var companyID: Int

    var body: some View {
        let co: Company? = store.engine?.state.company(companyID)
        let events: [ShareEvent] = store.engine?.shareEvents(companyID: companyID) ?? []
        LookPage(title: "Share history", detail: co?.name ?? "") {
            if events.isEmpty {
                Text("Nothing has happened to the shares yet.").mbText(.body, color: MB.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("empty-share-history")
            } else {
                MBRowStack {
                    ForEach(events) { (v: ShareEvent) in row(v, co: co) }
                }
            }
        }
    }

    private func row(_ v: ShareEvent, co: Company?) -> some View {
        let money: String = v.amount > 0 ? co.map { (c: Company) -> String in store.compact(v.amount, in: c) } ?? "" : ""
        return MBRow(title: ShareWords.title(v), subtitle: ShareWords.date(week: v.week, day: v.day), leading: { MBIconView(icon(v.kind), size: MB.Icon.m, color: MB.brass) }, trailing: {
            Text(money).mbText(.rowFigure, color: MB.ink).monospacedDigit()
        })
    }

    private func icon(_ k: ShareEvent.Kind) -> MBIcon {
        switch k {
        case .invited: return .personPlus
        case .newShares: return .plus
        case .youSold: return .coinIn
        case .holderSold: return .exchange
        case .boughtBack: return .coinOut
        case .companySold: return .handshake
        }
    }
}
