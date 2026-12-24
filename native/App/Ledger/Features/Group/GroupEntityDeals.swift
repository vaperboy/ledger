import SwiftUI
import GameCore
import Countries
import Businesses
import Events
import Simulation

struct GroupDealsSummary: ScreenSummary {
    struct Ask: Equatable, Sendable, Identifiable {
        var id: Int
        var title: String
        var body: String
        var options: [String]
        var sender: String
    }

    var asks: [Ask]
    var franchisorIDs: [Int]

    static func make(_ e: GameEngine, memberIDs: [Int]) -> GroupDealsSummary {
        let ids: Set<Int> = Set(memberIDs)
        let asks: [Ask] = e.state.messages.filter { (m: Message) -> Bool in
            m.status == "open" && ids.contains(m.companyID) && GroupEntityOwnership.isOwnerOffer(m)
        }.map { (m: Message) -> Ask in
            Ask(id: m.id, title: e.displayText(m.title, companyID: m.companyID), body: e.displayText(m.body, companyID: m.companyID),
                options: m.options.map { (o: JSONValue) -> String in e.displayText(o["l"].string, companyID: m.companyID) }, sender: m.from)
        }
        let franchisors: [Int] = memberIDs.filter { (id: Int) -> Bool in e.isFranchisor(companyID: id) }
        return GroupDealsSummary(asks: asks, franchisorIDs: franchisors)
    }
}

struct GroupEntityOwnership: View {
    @Environment(GameStore.self) var store
    var engine: GameEngine
    var entity: GroupEntity
    private var live: [Company] {
        entity.members.compactMap { (id: Int) -> Company? in engine.state.company(id) }.filter { (c: Company) -> Bool in c.status.isLive }
    }

    private var summary: GroupDealsSummary? {
        let ids: [Int] = live.map { (c: Company) -> Int in c.id }
        return store.summary("groupDeals.\(entity.id)") { (e: GameEngine) -> GroupDealsSummary in GroupDealsSummary.make(e, memberIDs: ids) }
    }

    var body: some View {
        let cos: [Company] = live
        let list: [Company] = cos
        VStack(alignment: .leading, spacing: MB.Space.xl) {
            ForEach(list) { (c: Company) in
                CompanyOwnershipSection(engine: engine, company: c)
            }
            ForEach(list) { (c: Company) in
                CompanySaleSection(engine: engine, company: c)
            }
            if let s = summary { offers(s) }
        }
    }

    @ViewBuilder private func offers(_ s: GroupDealsSummary) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            if s.asks.isEmpty && s.franchisorIDs.isEmpty && (engine.hostingVenues.isEmpty || engine.hostingGuests.isEmpty) {
                Text("No offers right now").mbText(.caption, color: MB.inkSoft)
                    .accessibilityIdentifier("empty-offers")
            }
            if !s.asks.isEmpty { GroupBids(engine: engine, asks: s.asks) }
            if !s.franchisorIDs.isEmpty { applicants(s.franchisorIDs) }
            HostingSection(engine: engine)
        }
    }

    static let ownerActions: Set<String> = ["own27"]
    static let ownerDecisions: Set<String> = ["t_pe", "t_activist"]
    static func isOwnerOffer(_ m: Message) -> Bool {
        ownerActions.contains(m.actionID) || (m.actionID == StrategicDecisions.action && ownerDecisions.contains(m.value("data")["id"].string))
    }

    private func applicants(_ ids: [Int]) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("Franchising").mbText(.cardTitle)
            ForEach(ids, id: \.self) { (id: Int) in FranchisingEntry(companyID: id) }
        }
    }
}

struct GroupEntityOffers: View {
    @Environment(GameStore.self) var store
    var engine: GameEngine
    var entity: GroupEntity

    var body: some View {
        let ids: [Int] = entity.members
        let sum: GroupDealsSummary? = store.summary("groupDeals.\(entity.id)") { (e: GameEngine) -> GroupDealsSummary in GroupDealsSummary.make(e, memberIDs: ids) }
        if let sum, !sum.asks.isEmpty { GroupBids(engine: engine, asks: sum.asks) }
    }
}

struct GroupBids: View {
    @Environment(GameStore.self) var store
    var engine: GameEngine
    var asks: [GroupDealsSummary.Ask]
    @State private var pending: PendingAction?

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("Bids and demands").mbText(.cardTitle)
            ForEach(asks) { (a: GroupDealsSummary.Ask) in
                VStack(alignment: .leading, spacing: MB.Space.s) {
                    HStack(alignment: .top, spacing: MB.Space.m) {
                        CompanyCrest(art: nil, size: .s44, label: a.sender)
                        VStack(alignment: .leading, spacing: MB.Space.xxs) {
                            Text(a.title).mbText(.bodyStrong).fixedSize(horizontal: false, vertical: true)
                            Text(a.body).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: MB.Space.s) { options(a) }
                        VStack(alignment: .leading, spacing: MB.Space.s) { options(a) }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .mbCard(lift: .flat)
            }
        }
        .mbConfirm($pending)
    }

    private func options(_ a: GroupDealsSummary.Ask) -> some View {
        ForEach(Array(a.options.enumerated()), id: \.offset) { (p: (offset: Int, element: String)) in
            MBChip(title: p.element) { ask(a.id, p.offset) }
                .accessibilityIdentifier("group-deal-\(p.offset)")
        }
    }

    private func ask(_ messageID: Int, _ i: Int) {
        guard let m = store.engine?.state.messages.first(where: { (x: Message) -> Bool in x.id == messageID }), m.options.indices.contains(i) else { return }
        let label: String = engine.displayText(m.options[i]["l"].string, companyID: m.companyID)
        let need: DecisionConfirmation = DecisionConfirm.confirmation(for: m, option: i)
        let run: () -> Void = {
            let ok: Bool = store.answer(messageID: messageID, option: i)
            if ok {
                MBHaptics.play(.outcomeGood)
                store.show(label + ".", tone: "good")
            } else {
                MBHaptics.play(.outcomeBad)
                store.show("That offer has already gone.", tone: "warn")
            }
        }
        if need.needsQuestion {
            pending = PendingAction(title: label, message: engine.displayText(m.title, companyID: m.companyID), button: label, destructive: need.irreversible, run: run)
        } else { run() }
    }
}
