import Foundation
import GameCore
import Countries
import Businesses

extension GameEngine {
    static let dayLineOrder: [(id: String, label: String)] = [
        ("revenue", "Sales"), ("wages", "Wages"), ("rent", "Rent"), ("supplies", "Supplies"), ("marketing", "Marketing"),
        ("equipment", "Equipment wear"), ("insurance", "Insurance"), ("interest", "Loan interest"), ("other", "Running costs"),
        ("oneoff", "One-off payments"), ("fines", "Fines"), ("losses", "Refunds and losses"), ("settled", "Last week's final count")
    ]

    static let dayLineOfBook: [String: String] = [
        "rev": "revenue", "cogs": "supplies", "wages": "wages", "rent": "rent", "mkt": "marketing", "ins": "insurance", "oth": "other",
        "acc": "other", "fin": "other", "dep": "equipment", "int": "interest", "fine": "fines", "loss": "losses"
    ]

    static let dayBookNames: [String: String] = [
        "rev": "Other sales", "cogs": "Supplies used", "wages": "Pay", "rent": "Rent for your premises", "mkt": "Advertising", "ins": "Insurance premiums",
        "oth": "Other running costs", "acc": "Accounting", "fin": "Finance fees", "dep": "Wear on equipment and vehicles", "int": "Interest",
        "fine": "Fines", "loss": "Money lost or written off"
    ]

    static let dayLineNotes: [String: String] = [
        "rent": "One day\u{2019}s share of the rent.",
        "equipment": "Wear on equipment you already own. No money left today.",
        "interest": "Today\u{2019}s share of the interest on your loans.",
        "other": "One day\u{2019}s share of what it costs each week to keep going.",
        "oneoff": "Paid once. It does not come back every day."
    ]

    static let weekdayNames: [String] = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]

    static func weekdayDate(week: Int, day: Int) -> String {
        let d = GameCalendar.date(week: week, dayOffset: day)
        return "\(weekdayNames[d.weekday]) \(d.day) \(GameCalendar.monthNames[d.month])"
    }

    func moneyLines(_ co: Company, facts: GameState.DayCompanyFacts?, booked: [String: Double], soldRevenue: Double, made: Double) -> [String: [DayReportItem]] {
        var parts: [String: [DayReportItem]] = [:]
        func add(_ line: String, _ name: String, _ amount: Double, quantity: Int = 1) {
            guard abs(amount) >= 0.000001 else { return }
            if let k = parts[line]?.firstIndex(where: { $0.label == name && $0.quantity == quantity }) { parts[line]?[k].amount += amount }
            else { parts[line, default: []].append(DayReportItem(id: "\(line)-\(parts[line]?.count ?? 0)", label: name, quantity: quantity, amount: amount)) }
        }
        func addCost(_ c: GameState.DayCost, amount: Double, oneOff: Bool) {
            guard var line = Self.dayLineOfBook[c.book] else { return }
            if oneOff && line == "other" { line = "oneoff" }
            let name: String = c.name.isEmpty ? Self.dayBookNames[c.book] ?? "Other" : c.name
            if line == "wages" && c.name.isEmpty {
                let crew: [StaffMember] = state.payrollMembers(of: co).filter { $0.monthlyWage > 0 }
                let split: [Double] = Self.split(amount, weights: crew.map(\.monthlyWage))
                if split.count == crew.count && !crew.isEmpty {
                    for i in crew.indices { add(line, state.people[crew[i].id]?.name ?? crew[i].role, split[i]) }
                    return
                }
            }
            add(line, name, amount)
        }
        func addSales(_ line: String, _ amount: Double, otherwise: String) {
            guard abs(amount) >= 0.000001 else { return }
            let sold: [SalesItems.SoldItem] = data.catalog[co.type].map { SalesItems.soldOn(co, $0, week: state.week, day: state.day) } ?? []
            let split: [Double] = Self.split(amount, weights: sold.map(\.revenue))
            if split.count == sold.count && !sold.isEmpty {
                for i in sold.indices { add(line, sold[i].name, split[i], quantity: sold[i].units) }
            } else {
                add(line, otherwise, amount)
            }
        }
        guard let facts else {
            for (book, value) in booked.sorted(by: { $0.key < $1.key }) {
                addCost(GameState.DayCost(book: book, name: "", amount: value), amount: book == "rev" ? value : -value, oneOff: false)
            }
            return parts
        }
        addSales("revenue", facts.daily ? soldRevenue : facts.gross, otherwise: facts.daily ? "Sales today" : "One day of this week's sales, after supplies")
        if facts.daily { addSales("supplies", -(soldRevenue - facts.gross), otherwise: "Supplies used today") }
        let weekly: Double = facts.week.reduce(0) { $0 + $1.amount }
        if weekly != 0 {
            for c in facts.week { addCost(c, amount: -facts.fixed * c.amount / weekly, oneOff: false) }
        } else if facts.fixed != 0 {
            add("other", Self.dayBookNames["oth"] ?? "Other", -facts.fixed)
        }
        add("interest", "Interest on your loans", -facts.interest)
        for c in facts.today { addCost(c, amount: c.book == "rev" ? c.amount : -c.amount, oneOff: true) }
        var remainder: Double = made - parts.values.reduce(0) { $0 + $1.reduce(0) { $0 + $1.amount } }
        if abs(remainder) >= 1 {
            if facts.slotDay {
                let books: Set<String> = Set((facts.week + facts.earlierWeek).map(\.book))
                for book in books.sorted() {
                    let names: Set<String> = Set((facts.week + facts.earlierWeek).filter { $0.book == book }.map(\.name))
                    for name in names.sorted() {
                        let now: Double = facts.week.first { $0.book == book && $0.name == name }?.amount ?? 0
                        let was: Double = facts.earlierWeek.first { $0.book == book && $0.name == name }?.amount ?? 0
                        let change: Double = was - now
                        guard abs(change) >= 1 else { continue }
                        let title: String = name.isEmpty ? Self.dayBookNames[book] ?? "Other" : name
                        add("settled", title + (change < 0 ? ", more than counted" : ", less than counted"), change)
                        remainder -= change
                    }
                }
            }
            let more: Bool = remainder > 0
            add("settled", facts.slotDay ? "Sales and supplies came to \(more ? "more" : "less") than counted" : "Counted on earlier days", remainder)
        } else if remainder != 0, let line = parts.max(by: { abs($0.value.first?.amount ?? 0) < abs($1.value.first?.amount ?? 0) })?.key {
            parts[line]?[0].amount += remainder
        }
        return parts
    }

    private func paidToday(_ id: String, company co: Company, amount: Double) -> [DayReportItem] {
        let paid: [StatementLine] = state.statement.filter { (l: StatementLine) -> Bool in
            guard l.week == state.week, l.day == state.day, l.companyID == co.id, l.isBusinessFlow, l.amount < 0 else { return false }
            let book: String = l.value("cat").string
            if id == "oneoff" { return DayAccrual.oneOffBooks.contains(book) }
            return Self.dayLineOfBook[book] == id
        }
        let named: Double = paid.reduce(0) { $0 + $1.amount }
        guard !paid.isEmpty, amount < 0, named >= amount - 0.005 else { return [] }
        var items: [DayReportItem] = paid.enumerated().map { DayReportItem(id: "\(id)-\($0.offset)", label: $0.element.baseLabel, quantity: 1, amount: $0.element.amount) }
        if amount - named < -0.5 {
            items.append(DayReportItem(id: "\(id)-share", label: "A day\u{2019}s share of the weekly bill", quantity: 1, amount: amount - named))
        } else if let last = items.indices.last {
            items[last].amount += amount - named
        }
        return items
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
