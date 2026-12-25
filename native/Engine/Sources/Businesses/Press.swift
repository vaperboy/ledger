import Foundation
import GameCore
import Countries
import Finance

public enum Press {
    public static let interviewAction = "pr28int"

    public static func paperName(_ s: GameState, data: GameData) -> String {
        let cc = s.homeCountryCode
        guard let c = data.countries[cc], let city = c.city(s.player.cityID) ?? c.cities.first else { return CountryTraits.text(cc, "paper") ?? "The Weekly Magnate" }
        let n = city.name
        return CountryTraits.cityPaperName(cc, city: n) ?? "The " + n + " Magnate"
    }

    static func state(_ s: GameState) -> JSONValue {
        s.rest[StateKey.press] ?? .object(["img": .object(["trust": 50, "bold": 50, "care": 50]), "iss": .array([]), "seen": 0, "top": .null, "lastInt": -99, "quote": .null])
    }

    public struct Image: Equatable, Sendable { public var trust: Double, bold: Double, care: Double }
    public static func image(_ s: GameState) -> Image {
        let i = state(s)["img"]; return Image(trust: i["trust"].double, bold: i["bold"].double, care: i["care"].double)
    }
    public static func imageWord(_ s: GameState) -> String {
        let i = image(s)
        let best = [("trust", i.trust), ("bold", i.bold), ("care", i.care)].max { $0.1 < $1.1 }!
        return best.1 < 55 ? "Not well known yet" : ["trust": "Seen as trustworthy", "bold": "Seen as bold", "care": "Seen as caring"][best.0]!
    }
    public static func moveImage(_ s: inout GameState, _ key: String, by d: Double) {
        var p = state(s); var img = p["img"]
        img[key] = .number(clamp(img[key].double + d, 0, 100)); p["img"] = img; s.rest[StateKey.press] = p
    }

    public static func add(_ s: inout GameState, priority: Double, head: String, deck: String = "") {
        s.addMessage(kind: MessageKind.press, from: "The press", title: head, body: deck, tone: "n", data: .object(["pri": .number(priority)]), route: .report)
    }

    public struct FrontPage: Equatable, Sendable { public var week: Int; public var headline: String; public var deck: String; public var side: [String] }
    public static func frontPages(_ s: GameState) -> [FrontPage] {
        state(s)["iss"].array.map { (i: JSONValue) -> FrontPage in
            let head: String = i["head"].string
            var seen: Set<String> = [NewsText.subject(head)]
            let side: [String] = i["side"].array.map { $0.string }.filter { (t: String) -> Bool in seen.insert(NewsText.subject(t)).inserted }
            return FrontPage(week: i["w"].int, headline: head, deck: i["deck"].string, side: side)
        }
    }

    static func issue(_ s: inout GameState) {
        let sur = s.player.name.split(separator: " ").last.map(String.init) ?? s.player.name
        var p = state(s)
        var cands: [(pri: Double, head: String, deck: String)] = []
        let seenID: Int = p["seen"].int
        for m in s.messages(since: seenID) where m.kind == MessageKind.press && s.week - m.week <= 1 {
            cands.append((m.value("data")["pri"].double, m.title, m.body))
        }
        if !p["quote"].isNull {
            cands.append((4.5, "\(sur): \"\(p["quote"].string)\"", "An interview with \(s.player.name)."))
            p["quote"] = .null
        }
        for m in s.worldNews.filter({ $0.week == s.week && !$0.title.hasPrefix("Tip: ") }).prefix(6) { cands.append((1, m.title, "")) }
        var printed: Set<String> = []
        let ranked = cands.sorted { $0.pri > $1.pri }.filter { (c: (pri: Double, head: String, deck: String)) -> Bool in printed.insert(NewsText.subject(c.head)).inserted }
        p["seen"] = .number(Double(s.nextID))
        if let top = ranked.first {
            var iss = p["iss"].array
            iss.insert(.object(["w": .number(Double(s.week)), "head": .string(top.head), "deck": .string(top.deck), "side": .array(ranked.dropFirst().prefix(4).map { .string($0.head) })]), at: 0)
            if iss.count > 12 { iss.removeLast(iss.count - 12) }
            p["iss"] = .array(iss)
        }
        s.rest[StateKey.press] = p
    }

    static let questions: [(cond: (GameState) -> Bool, q: String, answers: [(label: String, key: String, quote: String)])] = [
        ({ s in s.companies.contains { $0.status == .open && $0.activityHistory.suffix(3).reduce(0) { $0 + $1.profit } < 0 } }, "One of your companies is losing money. What went wrong?",
         [("Admit the mistakes", "trust", "We got some things wrong, and we are fixing them."), ("It is an investment", "bold", "Every big business loses money on the way up."), ("We will not cut jobs", "care", "We will turn it around without laying people off.")]),
        ({ s in s.companies.filter { $0.status == .open }.count >= 2 }, "You have grown fast. What is next?",
         [("Steady growth, no drama", "trust", "One step at a time, and we pay our bills."), ("Bigger, faster, abroad", "bold", "We are just getting started. Watch this space."), ("Better jobs in this town", "care", "More good jobs here, and giving something back.")]),
        ({ _ in true }, "What is the secret of your business?",
         [("Honest prices", "trust", "Fair prices and we keep our promises."), ("Outwork everyone", "bold", "We simply work harder than the competition."), ("Happy staff, happy customers", "care", "Treat your people well and they treat the customers well.")])]

    static func maybeInterview(_ s: inout GameState, data: GameData) {
        let p = state(s)
        guard s.week - p["lastInt"].int >= 13, s.companies.contains(where: { $0.status == .open }), s.week >= 16, s.random.chance(0.3) else { return }
        var pp = p; pp["lastInt"] = .number(Double(s.week)); s.rest[StateKey.press] = pp
        var qi = questions.count - 1
        for (i, q) in questions.enumerated() where q.cond(s) && s.random.chance(0.7) { qi = i; break }
        let q = questions[qi]
        var opts: [JSONValue] = q.answers.map { .option($0.label, "\"\($0.quote)\"") }
        opts.append(.option("No comment", "Says nothing, and it can look like you are hiding something."))
        let paper = paperName(s, data: data)
        s.postEvent(kind: "ask", from: "A reporter at \(paper)", title: "\(paper) wants an interview", body: "\"\(q.q)\"", tone: "n", status: "open", options: opts,
                     action: interviewAction, data: .object(["q": .number(Double(qi))]), expiresWeek: s.week + 2)
    }

    public static func answerInterview(_ s: inout GameState, questionIndex: Int, option idx: Int) {
        guard questions.indices.contains(questionIndex) else { return }
        let q = questions[questionIndex]
        guard q.answers.indices.contains(idx) else { moveImage(&s, "trust", by: -2); return }
        let a = q.answers[idx]
        moveImage(&s, a.key, by: 7)
        for k in ["trust", "bold", "care"] where k != a.key { moveImage(&s, k, by: -1) }
        var p = state(s); p["quote"] = .string(a.quote); s.rest[StateKey.press] = p
        let live = s.companies.indices.filter { s.companies[$0].status == .open }
        if a.key == "bold" { for i in live { s.companies[i].awareness = min(100, s.companies[i].awareness + 2) } }
        if a.key == "care" {
            for i in live {
                if s.companies[i].managerID != nil || !s[staffAt: i].isEmpty { s.companies[i].set(CompanyKey.mood, min(100, (s.companies[i].value(CompanyKey.mood).isNull ? 60 : s.companies[i].num(CompanyKey.mood)) + 2)) }
            }
        }
        if a.key == "trust" { s.credit = min(100, s.credit + 1) }
    }

    public static func weekly(_ s: inout GameState, data: GameData) {
        maybeInterview(&s, data: data)
        issue(&s)
    }
}
