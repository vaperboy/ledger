import Foundation
import GameCore

public enum InvoiceBook {
    public static let keep = 300

    public struct Line: Equatable, Sendable {
        public var description: String
        public var quantity: Double
        public var net: Double
    }

    public struct Record: Equatable, Sendable, Identifiable {
        public var id: String { number }
        public var number: String
        public var business: Int
        public var issuedWeek: Int
        public var dueWeek: Int
        public var customer: String
        public var gross: Double
        public var tax: Double
        public var lines: [Line]
        public var closed: String
        public var paidWeek: Int?
    }

    static func issue(_ bills: inout PlayerBills, business: Int, week: Int, customer: String, gross: Double, tax: Double, dueWeek: Int, lines: [Line]) -> String {
        bills.invoiceCount += 1
        let number = "INV-" + String(format: "%04d", bills.invoiceCount)
        bills.invoices.append(.object(["no": .string(number), "biz": .number(Double(business)), "w": .number(Double(week)), "due": .number(Double(dueWeek)), "cu": .string(customer), "g": .number(gross), "tax": .number(tax),
                                       "ln": .array(lines.map { .object(["d": .string($0.description), "q": .number($0.quantity), "a": .number($0.net)]) }), "st": "draft"]))
        if bills.invoices.count > keep { bills.invoices.removeFirst(bills.invoices.count - keep) }
        return number
    }

    static func sendDrafts(_ bills: inout PlayerBills, business: Int, week: Int) {
        for k in bills.invoices.indices where bills.invoices[k]["biz"].int == business && bills.invoices[k]["st"].string == "draft" {
            bills.invoices[k]["st"] = "sent"
            bills.invoices[k]["sw"] = .number(Double(week))
        }
    }

    public static func send(_ bills: inout PlayerBills, number: String, week: Int) -> Bool {
        guard let k = bills.invoices.lastIndex(where: { $0["no"].string == number && $0["st"].string == "draft" }) else { return false }
        bills.invoices[k]["st"] = "sent"
        bills.invoices[k]["sw"] = .number(Double(week))
        return true
    }

    static func close(_ bills: inout PlayerBills, number: String, paid: Bool, week: Int) {
        guard !number.isEmpty, let k = bills.invoices.lastIndex(where: { $0["no"].string == number }) else { return }
        bills.invoices[k]["st"] = .string(paid ? "paid" : "bad")
        bills.invoices[k]["pw"] = .number(Double(week))
    }

    public static func records(_ bills: PlayerBills, business: Int? = nil) -> [Record] {
        bills.invoices.filter { business == nil || $0["biz"].int == business }.map { j in
            Record(number: j["no"].string, business: j["biz"].int, issuedWeek: j["w"].int, dueWeek: j["due"].int, customer: j["cu"].string, gross: j["g"].double, tax: j["tax"].double,
                   lines: j["ln"].array.map { Line(description: $0["d"].string, quantity: $0["q"].double, net: $0["a"].double) }, closed: j["st"].string,
                   paidWeek: j["pw"].isNull ? nil : j["pw"].int)
        }
    }
}
