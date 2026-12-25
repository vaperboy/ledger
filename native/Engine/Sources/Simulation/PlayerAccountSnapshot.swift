import Foundation
import GameCore
import Finance
import Businesses
import SaveSystem
import OnlineLogic

public extension GameEngine {
    func accountSnapshot() -> AccountSnapshot? {
        guard state.rest[StateKey.saveVersion].map({ $0.int >= NativeSaveFormat.baseVersion }) ?? true else { return nil }
        let loans = state.loans
        let graceLeft = Banking.graceUntil(state).map { min(AccountSnapshot.graceWeekLimit, max(1, $0 - state.week)) } ?? 0
        let worth = Valuation.netWorth(state, trades: data.catalog).total
        let booked = OnlineSettlements.walletBooked(state)
        let held = PlayerInventory.heldTotal(state) + state.accountHeldInBids + state.sharedRentHeld
        return AccountSnapshot(currency: PlayerInventory.homeCurrency(state, data), cash: Self.bounded(state.cash - booked + held), netWorth: Self.bounded(worth),
                               loanTotal: max(0, Self.bounded(loans.reduce(0) { $0 + $1.balance } + state.contractDebt)), loanCount: min(500, loans.count + state.paymentContracts.filter(\.isOpen).count),
                               taxOwed: max(0, Self.bounded(TaxBills.owed(state))), wageShortfall: max(0, Self.bounded(state.bills.wageShortfalls.values.reduce(0, +))),
                               graceWeek: graceLeft, gameWeek: max(0, state.week), holdings: accountHoldings(), walletBooked: booked,
                               ack: OnlineSettlements.acknowledgedSync(state))
    }

    private static func bounded(_ value: Double) -> Double {
        guard value.isFinite else { return 0 }
        return (min(1e12, max(-1e12, value)) * 100).rounded() / 100
    }

    private static func isServerGoodName(_ name: String) -> Bool {
        (1...64).contains(name.count) && name.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || "_.:-".contains($0)) }
    }

    private func companyRecord(_ companyID: Int) -> AccountHolding {
        var view = state
        if let i = view.companyIndex(companyID), let held = view.companies[i].heldFrom {
            view.companies[i].status = held
            view.companies[i].heldFrom = nil
        }
        guard let company = view.company(companyID) else { return AccountHolding(kind: ServerValuationRules.recordKind, id: companyID) }
        let parts = CompanyPackage.worth(view, companyID: companyID, data: data) ?? CompanyWorthParts(earnings: 0, assets: 0, debts: 0)
        return AccountHolding(kind: ServerValuationRules.recordKind, id: companyID, value: Self.bounded(max(0, Valuation.tradingProfit(company, week: view.week))),
                              assets: Self.bounded(max(0, parts.assets)), debts: Self.bounded(max(0, parts.debts)), earnings: Self.bounded(max(0, parts.earnings)))
    }

    private static let holdingOrder: [AssetKind] = [.stockLot, .building, .plot, .equipment, .vehicle, .employmentContract]

    func accountHoldings() -> [AccountHolding] {
        let owner = state.playerOwner
        var rows: [AccountHolding] = []
        for kind in Self.holdingOrder {
            if kind == .stockLot { rows += listedGoodsAccountRows() }
            for record in state.holdings.held(by: owner, kind: kind).sorted(by: { $0.ref.id < $1.ref.id }) {
                guard rows.count < AccountSnapshot.holdingLimit, record.ref.id >= 0 else { continue }
                let value = Self.bounded(max(0, record.detail[BuildingDetail.value]?.double ?? record.detail[MarketStockDetail.value]?.double ?? record.detail["val"]?.double ?? 0))
                if kind == .stockLot {
                    guard let good = record.detail[MarketStockDetail.good]?.string, Self.isServerGoodName(good) else { continue }
                    let quantity = Int(min(1e9, max(0, (record.detail[MarketStockDetail.quantity]?.double ?? 0).rounded(.down))))
                    guard quantity > 0 else { continue }
                    rows.append(AccountHolding(kind: kind.rawValue, id: record.ref.id, good: good, quantity: quantity, value: value))
                } else {
                    rows.append(AccountHolding(kind: kind.rawValue, id: record.ref.id, value: value, model: state.marketMachineKey(record.ref)?.rawValue))
                }
            }
        }
        for company in state.companies where (company.status.isLive || company.isHeldForSale) && company.id >= 0 && rows.count < AccountSnapshot.holdingLimit {
            rows.append(companyRecord(company.id))
        }
        return rows
    }

    private func listedGoodsAccountRows() -> [AccountHolding] {
        state.listedGoodsHolds.compactMap { hold in
            let quantity = Int(min(1e9, max(0, hold.quantity.rounded())))
            guard quantity > 0, let first = hold.lots.first, Self.isServerGoodName(hold.good) else { return nil }
            let value = hold.lots.reduce(0) { $0 + ($1.detail[MarketStockDetail.value]?.double ?? 0) }
            return AccountHolding(kind: AssetKind.stockLot.rawValue, id: first.id, good: hold.good, quantity: quantity, value: Self.bounded(max(0, value)))
        }
    }
}
