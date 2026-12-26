import SwiftUI
import GameCore
import Countries
import Businesses
import PlayerMarket
import OnlineLogic
import Simulation

extension GameStore {
    func settleClosingSales(now: Double = Date().timeIntervalSince1970) {
        guard engine?.dueClosingAuctions(now: now).isEmpty == false else { return }
        act { (e: inout GameEngine) in e.settleClosingAuctions(now: now) }
    }

    func postClosingLots(online: OnlineSession?) async {
        guard let online, online.isSignedIn, let engine else { return }
        let now: Double = Date().timeIntervalSince1970
        let open: [ClosingAuction] = engine.openClosingAuctions().filter { $0.endsAt > now }
        guard open.contains(where: { $0.lots.contains(where: \.canBePosted) }) else { return }
        await online.shareProgress(from: engine)
        await online.syncValue(from: engine)
        for auction in open {
            for lot in auction.lots where lot.canBePosted {
                guard let model = lot.model, self.engine?.closingAuction(companyID: auction.companyID)?.lots.first(where: { $0.id == lot.id })?.serverID == nil else { continue }
                let kind: String = lot.kind == .goods ? "goods" : "equipmentOrVehicle"
                let posted: String? = try? await online.service.cityBargainSell(companyKey: "own.\(auction.companyID)", kind: kind, country: lot.countryCode ?? engine.state.homeCountryCode,
                                                                               good: model, asset: lot.assetRef, quantity: lot.left, price: lot.ask, ageYears: lot.ageYears)
                guard let posted else { continue }
                act { (e: inout GameEngine) in e.noteClosingListing(companyID: auction.companyID, lotID: lot.id, serverID: posted) }
                try? await online.service.cityBargainName(listingID: posted, company: auction.company)
            }
        }
    }
}

struct ClosingAuctionCard: View {
    @Environment(GameStore.self) private var store
    var auction: ClosingAuction

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text(auction.company).mbText(.cardTitle, color: MB.ink).fixedSize(horizontal: false, vertical: true)
            if auction.settled {
                Text("This sale is over.").mbText(.caption, color: MB.inkSoft)
            } else {
                TimelineView(.periodic(from: .now, by: 60)) { (context: TimelineViewDefaultContext) in
                    RealTimeLabel("Ends in \(RealTimeWords.wait(auction.secondsLeft(at: context.date.timeIntervalSince1970)))")
                }
            }
            MBRowStack(inset: 0) {
                ForEach(auction.lots) { (lot: ClosingLot) in row(lot) }
                if auction.debtLeft > 0.5 { figure("Debts still to pay", money(auction.debtLeft)) }
                figure("Paid to you", money(auction.paidToOwner))
                if auction.fromAccount > 0.5 { figure("Taken from your account", money(auction.fromAccount)) }
            }
        }
        .padding(MB.Space.l)
        .mbCard(lift: .flat)
        .accessibilityIdentifier("closing-auction-\(auction.companyID)")
    }

    private func money(_ value: Double) -> String { store.engine?.homeCurrency.amount(value) ?? "" }

    private func line(_ lot: ClosingLot) -> String {
        if lot.soldToPlayers > 0 && lot.left == 0 { return "A player bought it" }
        if auction.settled { return "The city bought it" }
        if lot.serverID != nil { return "Players can buy it for \(store.unitPrice(lot.ask)) each" }
        return "The city pays \(money(lot.cityPrice)) at the end"
    }

    private func row(_ lot: ClosingLot) -> some View {
        MBRow(title: lot.quantity > 1 ? "\(lot.name), \(lot.quantity)" : lot.name, subtitle: line(lot), trailing: {
            Text(money(auction.settled ? lot.playersPaid + lot.cityPaid : lot.playersPaid + lot.cityPrice)).mbText(.rowFigure, color: MB.ink).monospacedDigit()
        })
    }

    private func figure(_ title: String, _ value: String) -> some View {
        MBRow(title: title, trailing: { Text(value).mbText(.rowFigure, color: MB.ink).monospacedDigit() })
    }
}
