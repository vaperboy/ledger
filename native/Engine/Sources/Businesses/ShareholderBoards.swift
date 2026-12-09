import Foundation
import GameCore
import Countries
import Employees
import Finance

extension ManagerModel {

    static let maxBoard = 7

    public static func boardKey(_ s: GameState, _ co: Company) -> String { "co:\(co.id)" }
    static func keyID(_ k: String) -> Int { Int(k.dropFirst(3)) ?? 0 }
    static func emptyBoard() -> JSONValue { .object(["last": -99]) }

    public static func board(_ s: GameState, key: String) -> JSONValue {
        let b: JSONValue = s.company(keyID(key))?.value("brd") ?? .null
        return b.isNull ? emptyBoard() : b
    }
    static func writeBoard(_ s: inout GameState, key: String, _ b: JSONValue) {
        if let i = s.companyIndex(keyID(key)) { s.companies[i].set("brd", b) }
    }
    public static func boardKeys(_ s: GameState) -> [String] {
        s.companies.filter { $0.status.isLive && $0.status != .setup }.map { "co:\($0.id)" }
    }
    public static func boardCompanies(_ s: GameState, key: String) -> [Company] {
        s.company(keyID(key)).map { $0.status.isLive ? [$0] : [] } ?? []
    }
    public static func boardName(_ s: GameState, key: String) -> String { s.company(keyID(key))?.name ?? "Company" }
    static func holders(_ s: GameState, key: String) -> [(h: JSONValue, co: Company)] {
        boardCompanies(s, key: key).flatMap { c in c.value("holders").array.filter { $0["pct"].double > 0 }.map { ($0, c) } }
    }
    public static func boardActive(_ s: GameState, key: String) -> Bool { !holders(s, key: key).isEmpty }
    static func ceoOpinion(_ co: Company, holder h: JSONValue) -> (yes: Bool, why: String) {
        let hist = co.activityHistory
        let p3 = hist.suffix(3).reduce(0) { $0 + $1.profit }
        let r3 = hist.suffix(3).reduce(0) { $0 + $1.revenue }
        let rPrev = hist.count >= 6 ? hist.dropLast(3).suffix(3).reduce(0) { $0 + $1.revenue } : r3
        let falling = r3 < rPrev * 0.97
        switch h["k27"].string {
        case "div": return p3 <= 0 ? (true, "No profit, no dividend. Time for someone else.") : (false, "It pays. I want the dividends to keep coming.")
        case "growth": return falling || p3 < 0 ? (true, "We are not growing. I want a leader who is.") : (false, "Sales are growing. Do not break it.")
        case "exit": return p3 < 0 ? (true, "A weak result hurts the price I get. Replace them.") : (false, "Leave it alone until I sell.")
        default: return p3 < 0 && hist.suffix(3).allSatisfy({ $0.profit < 0 }) ? (true, "Three losing months. I do not like it, but it has to change.") : (false, "I do not like change. Give them time.")
        }
    }
    static func ownerVote(_ s: GameState, kind: String, co: Company, holder h: JSONValue) -> Bool {
        if kind == "ceo" {
            let base = ceoOpinion(co, holder: h).yes
            return HashedRandom.first("ov13:\(h["name"].string):\(kind):\(s.week)") < 0.9 ? base : !base
        }
        let p3 = co.activityHistory.suffix(3).reduce(0) { $0 + $1.profit }
        let base = kind == "sell" || kind == "close" ? p3 < 0 : p3 > 0
        return HashedRandom.first("ov13:\(h["name"].string):\(kind):\(s.week)") < 0.85 ? base : !base
    }
    public struct VoteLine: Identifiable, Equatable, Sendable {
        public var id: String
        public var name: String
        public var title: String
        public var yes: Bool
        public var reason: String
        public var percent: Double
        public var isYou: Bool
    }
    public struct BoardVote: Equatable, Sendable {
        public var owners: [VoteLine]
        public var percentYes: Double
        public var passes: Bool
        public var decidingOwner: String?
        public var pushedThroughAlone: Bool
        public var active: Bool
    }

    public static func boardVote(_ s: GameState, kind: String, companyID: Int, advisory: Bool = false) -> BoardVote {
        let none = BoardVote(owners: [], percentYes: 100, passes: true, decidingOwner: nil, pushedThroughAlone: false, active: false)
        guard let co = s.company(companyID) else { return none }
        let key = boardKey(s, co)
        guard boardActive(s, key: key) || advisory else { return none }
        let active = boardActive(s, key: key)
        var owners = [VoteLine(id: "you", name: "\(s.player.name) (you)", title: "Owner", yes: true, reason: "", percent: co.ownership, isYou: true)]
        for x in holders(s, key: key) where x.co.id == co.id {
            owners.append(VoteLine(id: x.h["name"].string, name: x.h["name"].string, title: "Co-owner", yes: ownerVote(s, kind: kind, co: co, holder: x.h),
                                   reason: kind == "ceo" ? ceoOpinion(co, holder: x.h).why : "", percent: x.h["pct"].double, isYou: false))
        }
        let yesPct = owners.filter { $0.yes }.reduce(0) { $0 + $1.percent }
        let big = owners.first { $0.percent >= 51 }
        let ballots: [CoOwnership.Stake] = owners.enumerated().map { (n: Int, l: VoteLine) -> CoOwnership.Stake in
            let held = co.value(CompanyKey.shareholders).array.first { $0["name"].string == l.name }
            let since: Int = l.isYou || held == nil || held!["w0"].isNull ? co.foundedWeek : held!["w0"].int
            return CoOwnership.Stake(id: "\(n)", name: l.name, shares: l.percent, since: since, isYou: l.isYou)
        }
        let yesIDs = Set(owners.enumerated().filter { $0.element.yes }.map { "\($0.offset)" })
        let pass = CoOwnership.passes(ballots, yes: yesIDs)
        let lonely = pass && owners.count > 1 && owners.filter { !$0.isYou }.allSatisfy { !$0.yes }
        return BoardVote(owners: owners, percentYes: yesPct, passes: pass, decidingOwner: big?.name, pushedThroughAlone: lonely, active: active)
    }

    public enum CEOChange: Equatable, Sendable {
        case dismissed
        case voteFailed(percentYes: Int)
        case blocked(weeks: Int)
        case refused(String)
    }
    public static func proposeCEOChange(_ s: inout GameState, companyID: Int, data: GameData, shareholdersMet: Bool = false) -> CEOChange {
        guard let ci = s.companyIndex(companyID), s.companies[ci].managerID != nil, s.companies[ci].status.isLive else { return .refused("There is nobody to replace.") }
        let co = s.companies[ci]
        if !co.value("ceoBlk").isNull, co.int("ceoBlk") > s.week { return .blocked(weeks: co.int("ceoBlk") - s.week) }
        let vote = boardVote(s, kind: "ceo", companyID: companyID, advisory: true)
        func moveHolders(_ names: Set<String>, _ delta: Double) {
            var list = s.companies[ci].value(CompanyKey.shareholders).array
            for k in list.indices where names.contains(list[k]["name"].string) { list[k]["sat"] = .number(clamp((list[k]["sat"].isNull ? 60 : list[k]["sat"].double) + delta, 0, 100)) }
            s.companies[ci].set(CompanyKey.shareholders, .array(list))
        }
        let yes = Set(vote.owners.filter { !$0.isYou && $0.yes }.map { $0.name }), no = Set(vote.owners.filter { !$0.isYou && !$0.yes }.map { $0.name })
        if vote.active && !vote.passes && !shareholdersMet {
            s.companies[ci].set("ceoBlk", s.week + 8)
            s.companies[ci].set(CompanyKey.mood, max(0, mood(s.companies[ci]) - 8))
            moveHolders(no, 3)
            s.note("The co-owners of \(co.name) voted against replacing the manager. The manager knows you tried.", tone: "n", companyID: companyID)
            return .voteFailed(percentYes: Int(saturating: jsRound(vote.percentYes)))
        }
        fire(&s, companyID: companyID, data: data)
        if vote.active {
            if vote.pushedThroughAlone { recordPushedThrough(&s, companyID: companyID) }
            else { moveHolders(yes, 4); moveHolders(no, -3) }
        }
        return .dismissed
    }
    public static func recordPushedThrough(_ s: inout GameState, companyID: Int) {
        guard let i = s.companyIndex(companyID) else { return }
        var H = s.companies[i].value(CompanyKey.shareholders).array
        for k in H.indices { H[k]["mood"] = .number(max(0, (H[k]["mood"].isNull ? 60 : H[k]["mood"].double) - 8)) }
        s.companies[i].set(CompanyKey.shareholders, .array(H))
        s.note("Pushed through against the others at \(s.companies[i].name). They are not happy.", tone: "bad", companyID: companyID)
    }
}
