import XCTest

final class FirstMinuteTour: LoopTourCase {
    static let daysInARow = 5

    func testFirstMinute() {
        foundFirstCompany()
        guard let arrived = reachHome() else { return }
        calibrateQueryCost(on: "next-day")
        waitFor("home: Next day is ready and no decision card is on Home", within: LoopBudget.comprehension, since: arrived) { element("next-day").exists && homeHoldsNoDecision() }
        let asking: [String] = attention()
        record(asking.isEmpty, "home: nothing else asks for attention", asking.isEmpty ? "clean" : asking.joined(separator: ", "))
        clearAttention()
        shot("home-move-card")
        var days: [LoopDay] = []
        for number in 1...Self.daysInARow {
            guard let day = playDay(number) else { break }
            days.append(day)
        }
        record(days.count == Self.daysInARow, "five days in a row", "\(days.count) of \(Self.daysInARow) days played")
        let drops: Int = days.filter { (d: LoopDay) -> Bool in d.dropSeen }.count
        record(drops >= 1, "drops: at least one reveal in five days", "\(drops) of \(days.count) days")
        let effects: Set<String> = Set(days.map { (d: LoopDay) -> String in d.effect })
        record(effects.count > 1, "effects: the lines differ between days", "\(effects.count) different lines in \(days.count) days")
    }
}
