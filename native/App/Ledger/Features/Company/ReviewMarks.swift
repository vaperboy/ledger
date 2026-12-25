import GameCore
import Simulation

enum ReviewMarks {
    static let noReviews = "Banks, energy companies and clubs have no customer reviews."

    static func key(_ companyID: Int) -> String { "reviews.\(companyID)" }

    static func reviewed(family: String?) -> Bool { !["fin", "energy", "club"].contains(family ?? "") }

    static func isNew(_ line: ReviewLine, week: Int, seen: Int?) -> Bool {
        guard let seen else { return false }
        return week - line.weeksAgo > seen
    }

    static func hasNew(_ lines: [ReviewLine], week: Int, seen: Int?) -> Bool {
        lines.contains { (line: ReviewLine) -> Bool in isNew(line, week: week, seen: seen) }
    }
}

extension GameStore {
    func reviewsSeen(_ companyID: Int) -> Int? { seenMarks.ints[ReviewMarks.key(companyID)] }

    func markReviewsSeen(_ companyID: Int) {
        guard let week = engine?.state.week, reviewsSeen(companyID) != week else { return }
        var marks: UpdateMarks = seenMarks
        marks.ints[ReviewMarks.key(companyID)] = week
        seenMarks = marks
        marks.save("seen")
    }
}
