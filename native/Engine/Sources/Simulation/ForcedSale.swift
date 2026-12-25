import Foundation
import GameCore
import Finance
import Businesses

struct ForcedSaleOutcome: Equatable, Sendable {
    var soldNames: [String] = []
    var auctionNames: [String] = []
    var raised: Double = 0
}

enum ForcedSale {
    static let priceShare = 0.75

    static let auctionWeeks = 8

    static func run(_ s: inout GameState) -> ForcedSaleOutcome {
        var outcome = ForcedSaleOutcome()
        for waiting in s.homesRecord.repossessions {
            if s.holdings.record(AssetRef(kind: .building, id: waiting.buildingID))?.owner != s.playerOwner {
                s.endRepossession(waiting.buildingID)
            } else if !waiting.sent && s.week - waiting.week >= auctionWeeks {
                sellWaiting(&s, buildingID: waiting.buildingID)
            }
        }
        for candidate in ForcedSaleCandidates.all(s) {
            if s.cash + s.repossessionsAwaited >= 0 { break }
            if s.homesRecord.auctionsOpen == true, case .idleHolding(let ref) = candidate.item, ref.kind == .building {
                var record = s.homesRecord
                record.repossessions.append(HomeRepossession(buildingID: ref.id, week: s.week, sent: false))
                s.homesRecord = record
                outcome.auctionNames.append(candidate.name)
                continue
            }
            outcome.raised += sell(candidate, &s)
            outcome.soldNames.append(candidate.name)
        }
        return outcome
    }

    static func nothingLeftToSell(_ s: GameState) -> Bool { s.homesRecord.repossessions.isEmpty && ForcedSaleCandidates.all(s).isEmpty }

    static func sellWaiting(_ s: inout GameState, buildingID: Int) {
        guard s.homesRecord.repossessions.contains(where: { $0.buildingID == buildingID }) else { return }
        s.endRepossession(buildingID)
        let ref = AssetRef(kind: .building, id: buildingID)
        guard let record = s.holdings.record(ref), record.owner == s.playerOwner else { return }
        _ = sell(ForcedSaleCandidate(tier: .emptyBuilding, item: .idleHolding(ref), name: "an empty building", value: record.securityValue), &s)
    }

    static func settleSecured(_ s: inout GameState, ref: AssetRef, from price: Double) {
        let secured = s.loans.filter { $0.security == ref }.map(\.id)
        let repaid = price - payOffSecuredLoans(&s, loanIDs: secured, from: price)
        if repaid > 0 { Payments.playerPays(&s, repaid, label: "Loan paid from the auction") }
        for i in s.loans.indices where s.loans[i].security == ref { s.loans[i].security = nil }
    }

    private static func sell(_ candidate: ForcedSaleCandidate, _ s: inout GameState) -> Double {
        let price = jsRound(candidate.value * priceShare)
        var securedLoans: [Int] = []
        switch candidate.item {
        case .idleHolding(let ref):
            securedLoans = s.loans.filter { $0.security == ref }.map(\.id)
            if ref.kind == .building { s.moveLotsToYard(from: ref) }
            try? s.holdings.remove(ref)
        case .businessStock(let id):
            guard let i = s.companyIndex(id) else { return 0 }
            s.companies[i].inventory = 0
            s.removeMarketStock(ofBusiness: id)
        case .businessEquipment(let id):
            let refs = s.holdings.used(by: id).filter { $0.ref.kind == .equipment || $0.ref.kind == .vehicle }.map(\.ref)
            securedLoans = s.loans.filter { loan in loan.security.map(refs.contains) ?? false }.map(\.id)
            s.releaseEquipmentAndVehicles(of: id)
        case .businessBuilding(let id), .runningBusiness(let id):
            guard let i = s.companyIndex(id) else { return 0 }
            securedLoans = s.loans(onAssetsOf: id).map(\.id)
            closeOut(&s, companyIndex: i)
        }
        let kept = payOffSecuredLoans(&s, loanIDs: securedLoans, from: price)
        Payments.playerReceives(&s, kept, label: "Sold by the bank: \(candidate.name)")
        dropDeadSecurity(&s)
        return kept
    }

    private static func closeOut(_ s: inout GameState, companyIndex i: Int) {
        let id = s.companies[i].id
        let end = CompanyEnd(s, s.companies[i], kind: .seizedByBank)
        s.endContracts(ofBusiness: id)
        EquipmentMarket.endAllLeases(&s, companyIndex: i)
        s.releaseEquipmentAndVehicles(of: id)
        s.removeMarketStock(ofBusiness: id)
        s.removeOwnedBuildings(of: id)
        s.endLeasedBuildings(of: id)
        s.bills.receivables.removeAll { $0.business == id }
        s.companies[i].status = .sold
        s.companies[i].end = end
        s.stats.companiesSold += 1
    }

    private static func payOffSecuredLoans(_ s: inout GameState, loanIDs: [Int], from price: Double) -> Double {
        var left = price
        for id in loanIDs {
            guard let loan = s.loans.first(where: { $0.id == id }) else { continue }
            let paid = min(left, loan.balance)
            Banking.close(loanID: id, repaid: paid, keep: true, state: &s)
            left -= paid
        }
        return left
    }

    private static func dropDeadSecurity(_ s: inout GameState) {
        for i in s.loans.indices {
            guard let ref = s.loans[i].security, s.holdings.record(ref) == nil else { continue }
            s.loans[i].security = nil
        }
    }
}
