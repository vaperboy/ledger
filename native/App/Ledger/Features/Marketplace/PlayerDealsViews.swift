import SwiftUI
import GameCore
import Countries
import Finance
import Events
import Businesses
import Simulation

struct PlayerFranchiseShelfSummary: ScreenSummary {
    struct Item: Equatable, Sendable, Identifiable {
        var id: String
        var brand: String
        var tradeID: String
        var tradeName: String
        var owner: String
        var ownerID: String
        var isFriend: Bool
        var baseFee: Double
        var royalty: Double
        var units: Int
        var linked: Bool
        var applied: Bool
    }

    var items: [Item]
    var currencyCode: String

    @MainActor static func make(_ e: GameEngine, deals: PlayerDealsStore) -> PlayerFranchiseShelfSummary {
        let cur: Currency = e.homeCurrency
        let items: [Item] = deals.franchiseOffers(e).map { (l: PlayerDeals.FranchiseListing) -> Item in
            Item(id: l.id, brand: l.brandName, tradeID: l.tradeID, tradeName: e.data.catalog[l.tradeID]?.name ?? l.tradeID, owner: l.ownerName, ownerID: l.ownerID,
                 isFriend: l.isFriend, baseFee: cur.scaledPrice(l.baseFee), royalty: l.royalty, units: l.units,
                 linked: deals.service.buyerLinkKeys.contains(l.linkKey), applied: e.franchiseBrand("P:" + l.id) != nil)
        }.filter { (i: Item) -> Bool in !i.applied }
        return PlayerFranchiseShelfSummary(items: items, currencyCode: cur.country.currencyCode)
    }
}

struct PlayerFranchiseShelf: View {
    @Environment(GameStore.self) var store
    @ObservedObject private var deals: PlayerDealsStore = PlayerDealsStore.shared
    @State private var pending: PendingAction?
    @State private var sending = false

    private var summary: PlayerFranchiseShelfSummary? {
        let shared: PlayerDealsStore = deals
        return store.summary("franchiseShelf", stamp: "\(shared.revision)") { (e: GameEngine) -> PlayerFranchiseShelfSummary in
            MainActor.assumeIsolated { PlayerFranchiseShelfSummary.make(e, deals: shared) }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            if let e = store.engine, let s = summary {
                HStack {
                    Text("Open offers from players").mbText(.cardTitle)
                    Spacer(minLength: 0)
                    Text("\(s.items.count)").mbText(.caption, color: MB.inkFaint)
                }
                if s.items.isEmpty {
                    Text("No player is taking franchisees right now. Offers appear here when they open.").mbText(.caption, color: MB.inkFaint)
                        .fixedSize(horizontal: false, vertical: true)
                }
                ForEach(s.items) { (i: PlayerFranchiseShelfSummary.Item) in offer(e.homeCurrency, i) }
            }
        }
        .mbConfirm($pending)
        .task { deals.sync(store) }
    }

    private func figure(_ label: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            Text(label).mbText(.micro, color: MB.inkFaint)
            Text(text).mbText(.smallFigure).monospacedDigit()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func offer(_ cur: Currency, _ i: PlayerFranchiseShelfSummary.Item) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            HStack(spacing: MB.Space.m) {
                CompanyCrest(art: EmpireArt.trade(i.tradeID), size: .s44, label: i.brand)
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(i.brand).mbText(.name).lineLimit(2)
                    Text("\(i.tradeName) \u{00B7} run by \(i.owner)").mbText(.caption, color: MB.inkSoft).lineLimit(2)
                }
                Spacer(minLength: 0)
                if i.isFriend { MBStatusPill(text: "Friend", state: .ok) }
                AuthorSafetyButton(author: .player(i.ownerID, i.owner, about: i.brand), compact: true)
            }
            HStack(alignment: .top) {
                figure("Entry fee", cur.compact(i.baseFee))
                figure("Royalty", Figures.percent(i.royalty, decimals: 1))
                figure("Units", "\(i.units)")
            }
            if i.linked {
                Text("Not available: linked account").mbText(.caption, color: MB.loss)
            } else {
                Button("Apply") { ask(i) }
                    .buttonStyle(MBSecondaryButtonStyle(size: .small))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard(lift: .flat)
    }

    private func ask(_ i: PlayerFranchiseShelfSummary.Item) {
        pending = PendingAction(title: "Apply to \(i.brand)?", message: "You apply to run a unit under this brand. \(i.owner) reviews you, then you agree the terms.", button: "Apply") { apply(i.id) }
    }

    private func listing(_ id: String) -> PlayerDeals.FranchiseListing? {
        guard let e = store.engine else { return nil }
        return deals.franchiseOffers(e).first { (l: PlayerDeals.FranchiseListing) -> Bool in l.id == id }
    }

    private func apply(_ id: String) {
        guard let l = listing(id), let e = store.engine else { return }
        guard l.fromServer else { applyHere(l); return }
        guard !sending else { return }
        sending = true
        let figures: PlayerDeals.PlayerApplicant = e.franchiseApplicantFigures()
        Task { @MainActor in
            defer { sending = false }
            do {
                try await deals.service.apply(franchise: l, applicant: figures)
                applyHere(l)
            } catch {
                MBHaptics.play(.refuse)
                store.show((error as? OnlineError)?.errorDescription ?? "The application could not be sent. Check your connection and try again.", tone: "warn")
            }
        }
    }

    private func applyHere(_ l: PlayerDeals.FranchiseListing) {
        let result: FranchiseBrands.ApplyResult? = store.act({ (e: inout GameEngine) -> FranchiseBrands.ApplyResult? in
            guard let id = e.importPlayerFranchise(l) else { return nil }
            return e.applyToFranchiseBrand(id)
        }) ?? nil
        switch result {
        case .ok?:
            MBHaptics.play(.stamp)
            store.show("Applied to \(l.brandName). They answer within a few days.", tone: "good")
        case .already?: store.show("You have already applied to \(l.brandName).", tone: "n")
        case .closed(let why)?: MBHaptics.play(.refuse); store.show(why, tone: "warn")
        case nil: MBHaptics.play(.refuse); store.show("This brand is not taking applications now.", tone: "warn")
        }
    }
}
