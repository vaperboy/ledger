import Foundation
import GameCore

public enum MachineLeases {
    public static let termMonths = 36
    public static let equipmentMonthlyShare = 0.0235
    public static let vehicleMonthlyShare = 0.0215
    public static let buyoutShare = 0.25
    public static let earlyReturnMonths = 3
    public static let monthsPerWeek = 4.33

    public static func monthly(price: Double, isVehicle: Bool) -> Double {
        jsRound(price * (isVehicle ? vehicleMonthlyShare : equipmentMonthlyShare))
    }

    public static func buyoutPrice(of record: HoldingRecord) -> Double { jsRound(record.leasePrice * buyoutShare) }
    public static func earlyReturnFee(of record: HoldingRecord) -> Double { jsRound(record.leaseMonthly * Double(earlyReturnMonths)) }

    public static func leased(_ s: GameState) -> [HoldingRecord] {
        s.holdings.held(by: s.playerOwner).filter(\.isLeased)
    }

    public static func collectMonthly(_ s: inout GameState) {
        for record in leased(s) {
            if s.week >= record.leaseEndWeek {
                _ = try? s.holdings.remove(record.ref)
                s.note("The lease on \(record.leaseName) ended and it went back to the lessor.")
                continue
            }
            Payments.playerPays(&s, record.leaseMonthly, label: "Machine lease: \(record.leaseName)")
            if s.cash < -s.overdraftLimit {
                s.credit = clamp(s.credit - 4, 0, 100)
                s.note("You could not cover a lease payment in full.", tone: "bad")
            }
        }
    }

    @discardableResult
    public static func giveBack(_ s: inout GameState, _ ref: AssetRef) -> Bool {
        guard let record = s.holdings.record(ref), record.owner == s.playerOwner, record.isLeased else { return false }
        let fee = earlyReturnFee(of: record)
        guard s.cash >= fee else { return false }
        Payments.playerPays(&s, fee, label: "Lease ended early: \(record.leaseName)")
        _ = try? s.holdings.remove(ref)
        return true
    }

    @discardableResult
    public static func buyOut(_ s: inout GameState, _ ref: AssetRef) -> Bool {
        guard let record = s.holdings.record(ref), record.owner == s.playerOwner, record.isLeased else { return false }
        let price = buyoutPrice(of: record)
        guard s.cash >= price else { return false }
        Payments.playerPays(&s, price, label: "Lease bought out: \(record.leaseName)")
        var detail = record.detail
        for key in [MachineLeaseDetail.monthly, MachineLeaseDetail.endWeek, MachineLeaseDetail.price, MachineLeaseDetail.name] { detail[key] = nil }
        try? s.holdings.setDetail(ref, detail)
        return true
    }
}
