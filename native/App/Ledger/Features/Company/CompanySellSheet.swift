import SwiftUI
import GameCore
import Countries
import Businesses
import Events
import PlayerMarket
import Simulation

struct SellCompanyPage: View {
    @Environment(GameStore.self) var store
    @Environment(OnlineSession.self) private var online: OnlineSession?
    var companyID: Int
    @State private var whole = true
    @State private var percent: Double = 10
    @State private var toFriend = false
    @State private var refusal: String?
    @State private var friendsOpen = false

    var body: some View {
        MBTaskPage(title: "Put it up for sale") {
            if let e = store.engine, let co = e.state.company(companyID), let s = SaleSummary.make(e, companyID: companyID) {
                VStack(alignment: .leading, spacing: MB.Space.l) {
                    CompanyPictureCard(face: CompanyFace.of(e, co), height: 80, slim: true)
                    content(e, co, s)
                }
            } else {
                Text("This company cannot be sold now.").mbText(.body, color: MB.inkSoft)
            }
        }
        .modifier(CompanyColours(companyID: companyID))
        .navigationDestination(isPresented: $friendsOpen) { FriendsScreen().environment(store).environment(online) }
    }

    @ViewBuilder private func content(_ e: GameEngine, _ co: Company, _ s: SaleSummary) -> some View {
        let cur: Currency = e.currency(for: co)
        if s.isListedInMarketplace && !s.isListedPublic {
            listing(e, co, s)
        } else {
            form(e, co, s, cur)
        }
    }

    @ViewBuilder private func listing(_ e: GameEngine, _ co: Company, _ s: SaleSummary) -> some View {
        if let key = e.myServerListings.first(where: { $0.status == "open" && e.companyID(forListingKey: $0.key) == co.id })?.key {
            CompanyBidsView(key: key)
            if let listingID = e.businessListingID(companyID: co.id) {
                if let refusal { Text(refusal).mbText(.caption, color: MB.caution).fixedSize(horizontal: false, vertical: true) }
                HStack(spacing: MB.Space.s) {
                    MBConfirmButton(title: "Renew for " + RealTimeWords.days(e.marketListingDays), doneTitle: "Renewed", identifier: "mk-renew", awaits: true,
                                    action: { await answer(await MarketOwnWrite.renew(store, listingID), done: "Renewed.") })
                    MBConfirmButton(title: "Withdraw listing", doneTitle: "Withdrawn", tone: .danger, identifier: "mk-withdraw", awaits: true,
                                    action: { await answer(await MarketOwnWrite.withdraw(store, listingID), done: "Withdrawn.") })
                }
            }
        } else {
            VStack(alignment: .leading, spacing: MB.Space.m) {
                Text("For sale in Marketplace. Bids arrive there.").mbText(.body, color: MB.inkSoft)
                Button("Open Marketplace") { MBHaptics.play(.tick); store.openApp(.marketplace) }
                    .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                    .accessibilityIdentifier("sell-open-marketplace")
            }
        }
    }

    @MainActor private func answer(_ result: MarketActionResult, done: String) -> Bool {
        if case .refused(let why) = result {
            MBHaptics.play(.refuse)
            refusal = why
            return false
        }
        MBHaptics.play(.sealThud)
        store.show(done, tone: "good")
        return true
    }

    private func form(_ e: GameEngine, _ co: Company, _ s: SaleSummary, _ cur: Currency) -> some View {
        let offer: MarketSellableBusiness? = store.summary("trade.sell") { TradeSellSummary.make($0) }?.businesses.first { $0.companyID == companyID }
        let largest: Int = offer?.largestShare ?? 0
        let friendPossible: Bool = online != nil && store.levelOpen(.jointVentures) && e.jvCanStart(companyID: companyID)
        let canPart: Bool = largest >= 1 || friendPossible
        let canAll: Bool = offer?.canSellWhole ?? false
        let all: Bool = canAll && (whole || !canPart)
        let friend: Bool = !all && friendPossible && (toFriend || largest < 1)
        let lowest: Double = friend ? JVRules.smallestStakePercent : 1
        let highest: Double = friend ? JVRules.largestInvitePercent : Double(max(largest, 2))
        let pct: Double = min(max(percent.rounded(), lowest), highest)
        let after: Double = friend ? co.ownership * (1 - pct / 100) : max(0, co.ownership - pct)
        return VStack(alignment: .leading, spacing: MB.Space.l) {
            if canPart && canAll {
                MBSegmented(selection: $whole, items: [true, false], title: { (w: Bool) -> String in w ? "Whole business" : "A part of it" }, label: "How much",
                            identifier: { (w: Bool) -> String in w ? "sell-all" : "sell-some" })
            }
            if canPart && !canAll, let why = offer?.block {
                Text(why).mbText(.caption, color: MB.caution).fixedSize(horizontal: false, vertical: true)
            }
            if !all && canPart {
                VStack(alignment: .leading, spacing: MB.Space.xs) {
                    HStack {
                        Text("Part you sell").mbText(.name, color: MB.ink)
                        Spacer(minLength: MB.Space.s)
                        Text(Figures.percentPoints(pct, decimals: 0)).mbText(.rowFigure, color: MB.inkSoft).monospacedDigit()
                    }
                    MBSlider(value: $percent, range: lowest...highest, step: 1, marks: [], label: "Part you sell")
                        .accessibilityIdentifier("sell-part-percent")
                    Text(after > PublicRules.controlAbove ? "You still decide. At \(Figures.percentPoints(PublicRules.controlAbove, decimals: 0)) or less others could outvote you." : "Others could outvote you.")
                        .mbText(.caption, color: after > PublicRules.controlAbove ? MB.inkSoft : MB.caution)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            if friendPossible && !all && largest >= 1 {
                MBSegmented(selection: $toFriend, items: [true, false], title: { (f: Bool) -> String in f ? "A friend" : "Everyone on Marketplace" }, label: "To whom",
                            identifier: { (f: Bool) -> String in f ? "sell-to-friend" : "sell-to-everyone" })
            } else if friendPossible && all {
                Text("A friend can only get a part.").mbText(.caption, color: MB.inkSoft)
            }
            if friend, let online {
                Text("New shares. The company gets the money.").mbText(.caption, color: MB.inkSoft)
                JVInviteSheet(companyID: companyID, onFindFriends: { friendsOpen = true }, fixedPercent: pct)
                    .environment(store)
                    .environment(online)
            } else {
                let share: Int = all ? 100 : Int(saturating: pct)
                TradeListingEditor(target: .business(companyID), listed: {}, heading: false, share: share)
                    .environment(store)
                    .id(share)
            }
        }
    }
}

struct GoPublicPage: View {
    @Environment(GameStore.self) var store
    @Environment(MBEventCenter.self) private var events
    @Environment(\.dismiss) private var dismiss
    var companyID: Int
    @State private var percent = 100.0
    @State private var quote: CompanySale.PublicQuote?

    var body: some View {
        let co: Company? = store.engine?.state.company(companyID)
        LookPage(title: "Go public", detail: co?.name ?? "") {
            if let e = store.engine, let co {
                content(e, co)
            } else {
                MBEmptyState.nothingYet(title: "This company is no longer yours.", action: nil)
            }
        }
        .task(id: Int(saturating: percent.rounded())) {
            try? await Task.sleep(for: .milliseconds(50))
            guard !Task.isCancelled, let e = store.engine else { return }
            quote = e.publicQuote(companyID: companyID, percent: Int(saturating: percent.rounded()))
        }
    }

    private func content(_ e: GameEngine, _ co: Company) -> some View {
        let cur: Currency = e.currency(for: co)
        let pct: Int = Int(saturating: percent.rounded())
        let shown = Binding<Double>(get: { percent }, set: { (v: Double) in percent = (v / 5).rounded() * 5 })
        return VStack(alignment: .leading, spacing: MB.Space.m) {
            Text("\(co.name) \u{00B7} you own \(Figures.percentPoints(co.ownership, decimals: 0))").mbText(.caption, color: MB.inkSoft)
            Text(pct >= 100 ? "All of your part" : "\(Figures.percentPoints(Double(pct), decimals: 0)) of your part").mbText(.cardTitle)
            MBSlider(value: shown, range: 10...100, step: 5, marks: [], label: "Share of your part to sell")
                .accessibilityIdentifier("sell-percent")
            OwnershipBar(segments: [
                .init(id: "kept", label: "Kept", percent: Double(100 - pct), isYou: true),
                .init(id: "sold", label: "Sold", percent: Double(pct), isYou: false),
            ])
            Text("Shares list at a small discount. You keep control.").mbText(.caption, color: MB.inkSoft).lineLimit(2).fixedSize(horizontal: false, vertical: true)
            if let q = quote {
                figures(q, cur)
                if let why = q.problem { Text(why).mbText(.caption, color: MB.loss).fixedSize(horizontal: false, vertical: true) }
                action(q, co)
            }
        }
    }

    private func line(_ label: String, _ value: Double, _ cur: Currency, prefix: String = "", strong: Bool = false) -> some View {
        HStack {
            Text(label).mbText(strong ? .bodyStrong : .body, color: strong ? MB.ink : MB.inkSoft)
            Spacer(minLength: MB.Space.s)
            if !prefix.isEmpty { Text(prefix).mbText(.rowFigure, color: strong ? MB.ink : MB.inkSoft) }
            MBRollingFigure(value: value, currency: cur, role: .rowFigure, feedback: false)
        }
    }

    private func figures(_ q: CompanySale.PublicQuote, _ cur: Currency) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            line("Expected price", q.expected, cur)
            line("Fee and tax", q.fee + q.tax, cur, prefix: "\u{2212}")
            line("You get", q.youGet, cur, strong: true)
            HStack {
                Text("You keep").mbText(.body, color: MB.inkSoft)
                Spacer(minLength: MB.Space.s)
                Text(q.ownershipAfter < 0.5 ? "Nothing: sold" : "\(Figures.percentPoints(q.ownershipAfter, decimals: 0))").mbText(.rowFigure).monospacedDigit()
            }
        }
    }

    private func action(_ q: CompanySale.PublicQuote, _ co: Company) -> some View {
        MBConfirmButton(title: "Go public", doneTitle: "Listed", tone: .danger, identifier: "sell-go") { start(q, co) }
            .disabled(q.problem != nil)
            .accessibilityHint(q.problem ?? "")
    }

    private func start(_ q: CompanySale.PublicQuote, _ co: Company) {
        let id: Int = companyID
        let pct: Int = q.pct
        let name: String = co.name
        switch store.act({ $0.goPublic(companyID: id, percent: pct) }) {
        case .started?:
            dismiss()
            if let e = store.engine {
                events.post(MBEvent(id: "listed-\(id)", level: .moment, family: .dealSigned, title: "Listed", text: "\(name) is listed on the stock exchange.",
                                    amount: q.youGet, currencyCode: e.currency(for: co).country.currencyCode, companyID: id, face: nil,
                                    crest: EmpireArt.company(id, in: e), layout: .listing, seal: "Listed", painting: "moment.listed",
                                    feel: .bell, sound: .closingBell, link: nil, choices: [], messageID: nil))
            }
        case .refused(let why)?:
            MBHaptics.play(.refuse)
            store.show(why, tone: "warn")
        case nil: break
        }
    }
}
