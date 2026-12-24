import Foundation
import GameCore
import Countries
import Businesses

extension GameEngine {
    static let dayLineOrder: [(id: String, label: String)] = [
        ("revenue", "Revenue"), ("wages", "Wages"), ("rent", "Rent"), ("supplies", "Supplies"), ("marketing", "Marketing"),
        ("equipment", "Equipment"), ("insurance", "Insurance"), ("interest", "Loan interest"), ("other", "Running costs"),
        ("fines", "Fines"), ("losses", "Refunds and losses")
    ]

    static let dayLineOfBook: [String: String] = [
        "rev": "revenue", "cogs": "supplies", "wages": "wages", "rent": "rent", "mkt": "marketing", "ins": "insurance", "oth": "other",
        "acc": "other", "fin": "other", "dep": "equipment", "int": "interest", "fine": "fines", "loss": "losses"
    ]

    static let dayFixedBooks: [String] = ["wages", "rent", "mkt", "ins", "oth", "acc", "fin", "dep", "fine", "loss"]

    static let weekdayNames: [String] = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]

    static func weekdayDate(week: Int, day: Int) -> String {
        let d = GameCalendar.date(week: week, dayOffset: day)
        return "\(weekdayNames[d.weekday]) \(d.day) \(GameCalendar.monthNames[d.month])"
    }

    func moneyLines(_ co: Company, facts: GameState.DayCompanyFacts?, booked: [String: Double], soldRevenue: Double, made: Double) -> [String: Double] {
        var parts: [String: Double] = [:]
        func add(_ id: String, _ value: Double) { parts[id, default: 0] += value }
        func addBooked(_ books: [String: Double]) {
            for (book, value) in books {
                guard let id = Self.dayLineOfBook[book] else { continue }
                add(id, id == "revenue" ? value : -value)
            }
        }
        guard let facts else {
            addBooked(booked)
            return parts
        }
        let weights: [String: Double] = fixedCostWeights(co)
        add("revenue", facts.daily ? soldRevenue : facts.gross)
        if facts.daily { add("supplies", -(soldRevenue - facts.gross)) }
        if weights.isEmpty { add("other", -facts.fixed) } else { for (id, share) in weights { add(id, -facts.fixed * share) } }
        add("interest", -facts.interest)
        if !facts.slotDay { addBooked(facts.booked) }
        let remainder: Double = made - parts.values.reduce(0, +)
        if weights.isEmpty { add("other", remainder) } else { for (id, share) in weights { add(id, remainder * share) } }
        return parts
    }

    private func fixedCostWeights(_ co: Company) -> [String: Double] {
        for books in [co.activity.year, co.activity.total] {
            var byLine: [String: Double] = [:]
            for book in Self.dayFixedBooks {
                guard let id = Self.dayLineOfBook[book], let value = books[book], value > 0 else { continue }
                byLine[id, default: 0] += value
            }
            let total: Double = byLine.values.reduce(0, +)
            if total > 0 { return byLine.mapValues { $0 / total } }
        }
        return [:]
    }

    func lineItems(_ id: String, company co: Company, amount: Double) -> [DayReportItem] {
        switch id {
        case "revenue", "supplies":
            guard let bd = data.catalog[co.type] else { return [] }
            let sold: [SalesItems.SoldItem] = SalesItems.soldOn(co, bd, week: state.week, day: state.day)
            let split: [Double] = Self.split(amount, weights: sold.map(\.revenue))
            guard split.count == sold.count else { return [] }
            return sold.indices.map { DayReportItem(id: "\(id)-\($0)", label: sold[$0].name, quantity: sold[$0].units, amount: split[$0]) }
        case "wages":
            let crew: [StaffMember] = state.payrollMembers(of: co).filter { $0.monthlyWage > 0 }
            let split: [Double] = Self.split(amount, weights: crew.map(\.monthlyWage))
            guard split.count == crew.count else { return [] }
            return crew.indices.map { DayReportItem(id: "wages-\(crew[$0].id)", label: state.people[crew[$0].id]?.name ?? crew[$0].role, quantity: 1, amount: split[$0]) }
        default:
            return []
        }
    }

    static func split(_ total: Double, weights: [Double]) -> [Double] {
        let sum: Double = weights.reduce(0, +)
        guard !weights.isEmpty, sum > 0 else { return [] }
        var parts: [Double] = weights.dropLast().map { total * $0 / sum }
        parts.append(total - parts.reduce(0, +))
        return parts
    }

    func missedSales(facts: GameState.DayCompanyFacts?, units: Int, revenue: Double) -> Double? {
        guard let facts, units > 0, revenue > 0 else { return nil }
        let lost: Double = facts.stockLost >= 1 ? facts.stockLost.rounded() : facts.leaving.rounded()
        guard lost >= 1 else { return nil }
        return lost * revenue / Double(units)
    }

    func lostCustomersReason(_ co: Company, facts: GameState.DayCompanyFacts?) -> String? {
        guard let facts else { return nil }
        if facts.stockLost >= 1 {
            let n: Int = Int(facts.stockLost.rounded())
            return "\(n) \(n == 1 ? "customer" : "customers") found \(co.name) sold out."
        }
        guard facts.leaving >= 1 else { return nil }
        let n: Int = Int(facts.leaving.rounded())
        let head: String = "\(n) \(n == 1 ? "customer" : "customers") left the \(co.name) queue: "
        if let sick = state.staff(of: co).first(where: { ($0.sickUntilWeek ?? 0) > state.week }) {
            return head + (state.people[sick.id]?.name ?? "a team member") + " was off sick."
        }
        if let bd = data.catalog[co.type], let part = CapacityModel.compute(co, bd, World(state: state, data: data)).bottleneck {
            return head + part.label.lowercased() + " capacity was full."
        }
        return head + "no room left to serve them."
    }
}
