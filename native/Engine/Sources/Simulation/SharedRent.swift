import Foundation
import GameCore
import Finance
import Businesses

public struct SharedRentLine: Codable, Equatable, Sendable, Identifiable {
    public var key: String
    public var kind: String
    public var label: String
    public var amount: Double
    public var companyKey: String?
    public var covered: Bool

    public var id: String { key }

    public init(key: String, kind: String, label: String, amount: Double, companyKey: String? = nil, covered: Bool = false) {
        self.key = key
        self.kind = kind
        self.label = label
        self.amount = amount
        self.companyKey = companyKey
        self.covered = covered
    }
}

public struct SharedRentCharge: Codable, Equatable, Sendable {
    public var key: String
    public var amount: Double
    public var companyKey: String?
    public var kind: String
}

public struct SharedRentReport: Codable, Equatable, Sendable {
    public var month: Int
    public var week: Int
    public var charges: [SharedRentCharge]

    public var booked: Double { charges.reduce(0) { $0 + $1.amount } }
}

public struct SharedRentPaid: Codable, Equatable, Sendable {
    public var key: String
    public var paid: Double

    public init(key: String, paid: Double) {
        self.key = key
        self.paid = paid
    }
}

public struct SharedRentRecord: Codable, Equatable, Sendable {
    public var lines: [SharedRentLine] = []
    public var reports: [SharedRentReport] = []

    public init() {}
}

enum SharedRent {
    static let key = "sharedRent"
    static let reportLimit = 24

    static func monthEnd(_ s: inout GameState) {
        var record = s.sharedRentRecord
        guard !record.lines.isEmpty else { return }
        let date = GameCalendar.date(week: s.week, dayOffset: s.day)
        let month = date.year * 12 + date.month
        guard !record.reports.contains(where: { $0.month >= month }) else { return }
        var charges: [SharedRentCharge] = []
        for i in record.lines.indices {
            let line = record.lines[i]
            record.lines[i].covered = false
            guard !line.covered, line.amount.isFinite, line.amount > 0, s.cash >= line.amount else { continue }
            post(&s, paid: line.amount, kind: line.kind, companyKey: line.companyKey)
            charges.append(SharedRentCharge(key: line.key, amount: line.amount, companyKey: line.companyKey, kind: line.kind))
        }
        record.reports.append(SharedRentReport(month: month, week: s.week, charges: charges))
        while record.reports.count > reportLimit, let empty = record.reports.firstIndex(where: { $0.charges.isEmpty }) { record.reports.remove(at: empty) }
        s.sharedRentRecord = record
    }

    static func post(_ s: inout GameState, paid: Double, kind: String, companyKey: String?) {
        guard paid.isFinite, paid != 0 else { return }
        let tax = kind == "tax"
        let category = tax ? "tax" : "rent"
        let label = tax ? "Land tax" : "Rent"
        if let id = OnlineSettlements.companyID(fromKey: companyKey), let i = s.companyIndex(id), s.companies[i].status.isLive {
            var activity = s.companies[i].activity
            activity.add(category, paid)
            s.companies[i].activity = activity
            s.books.add(category, paid)
            AccountingLedger.note(category: category, label: label)
            Ledger.moveRaw(&s, -paid, businessID: id)
        } else {
            Ledger.move(&s, -paid, why: label)
        }
    }

    static func settle(_ s: inout GameState, month: Int, paid: [SharedRentPaid]) {
        var record = s.sharedRentRecord
        guard let at = record.reports.firstIndex(where: { $0.month == month }) else { return }
        let report = record.reports.remove(at: at)
        var total = 0.0
        var waiting = Dictionary(report.charges.map { ($0.key, $0) }, uniquingKeysWith: { a, _ in a })
        for line in paid where line.paid.isFinite && line.paid >= 0 {
            let local = waiting.removeValue(forKey: line.key)
            let known = record.lines.first { $0.key == line.key }
            post(&s, paid: line.paid - (local?.amount ?? 0), kind: local?.kind ?? known?.kind ?? String(line.key.prefix { $0 != ":" }), companyKey: local?.companyKey ?? known?.companyKey)
            total += line.paid
        }
        for left in waiting.values.sorted(by: { $0.key < $1.key }) {
            post(&s, paid: -left.amount, kind: left.kind, companyKey: left.companyKey)
        }
        s.sharedRentRecord = record
        if total != 0 { OnlineSettlements.setWalletBooked(&s, OnlineSettlements.walletBooked(s) - total) }
    }
}

extension GameState {
    public var sharedRentRecord: SharedRentRecord {
        get { (rest[SharedRent.key] ?? .null).decoded(as: SharedRentRecord.self) ?? SharedRentRecord() }
        set { rest[SharedRent.key] = newValue == SharedRentRecord() ? nil : JSONValue(encoding: newValue) }
    }

    public var sharedRentHeld: Double { sharedRentRecord.reports.reduce(0) { $0 + $1.booked } }
}

public extension GameEngine {
    var sharedRentReports: [SharedRentReport] { state.sharedRentRecord.reports }

    mutating func applySharedRentDue(_ lines: [SharedRentLine]) {
        guard state.sharedRentRecord.lines != lines else { return }
        update { s, _, _ in
            var record = s.sharedRentRecord
            record.lines = lines
            s.sharedRentRecord = record
        }
    }

    mutating func settleSharedRent(month: Int, paid: [SharedRentPaid]) {
        guard state.sharedRentRecord.reports.contains(where: { $0.month == month }) else { return }
        update { s, _, _ in SharedRent.settle(&s, month: month, paid: paid) }
    }
}
