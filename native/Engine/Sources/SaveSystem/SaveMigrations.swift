import Foundation
import GameCore

public struct SaveMigration: Sendable {
    public let name: String
    public let apply: @Sendable ([String: JSONValue]) -> [String: JSONValue]

    public init(_ name: String, _ apply: @escaping @Sendable ([String: JSONValue]) -> [String: JSONValue]) {
        self.name = name
        self.apply = apply
    }
}

public enum SaveMigrations {
    public static let steps: [SaveMigration] = [
        SaveMigration("close-old-company-sales") { state in
            var s = state
            guard let listings = s[StateKey.saleListings]?.array else { return s }
            var closed: [JSONValue] = []
            let names = Dictionary(uniqueKeysWithValues: (s["cos"]?.array ?? []).compactMap { c -> (Int, String)? in c["id"].isNull ? nil : (c["id"].int, c["name"].string) })
            for l in listings where !l["co"].isNull {
                closed.append(.object(["co": .number(Double(l["co"].int)), "name": .string(names[l["co"].int] ?? "your company")]))
            }
            s[StateKey.saleListings] = nil
            if !closed.isEmpty { s[StateKey.closedSaleListings] = .array((s[StateKey.closedSaleListings]?.array ?? []) + closed) }
            return s
        },
        SaveMigration("retire-old-rivals") { state in
            var s = state
            for key in ["rivals", "g27", "rvs", "rivSeq", "mwatch", "st27"] { s[key] = nil }
            let retiredMarketKeys = ["riv", "hire", "vac", "gone"]
            if var markets = s[StateKey.cityMarkets]?.object {
                for (key, var m) in markets.map({ ($0.key, $0.value.object) }) {
                    for k in retiredMarketKeys { m[k] = nil }
                    markets[key] = .object(m)
                }
                s[StateKey.cityMarkets] = .object(markets)
            }
            if var companies = s["cos"]?.array {
                for i in companies.indices {
                    var company = companies[i].object, flags = company["flags"]?.object ?? [:]
                    if let previous = flags["pw"]?["prev"], !previous.isNull { company["price"] = previous }
                    if let previous = flags["match27"]?["prev"], !previous.isNull { company["price"] = previous }
                    for k in ["pw", "match27", "brand27"] { flags[k] = nil }
                    if company["flags"] != nil { company["flags"] = .object(flags) }
                    companies[i] = .object(company)
                }
                s["cos"] = .array(companies)
            }
            let retiredDecisions: Set<String> = ["rival_call", "e_merger", "e_distress", "t_auction", "c_JP_succ"]
            let retiredActions: Set<String> = ["rvswar", "g27poach"]
            if let inbox = s["inbox"]?.array {
                s["inbox"] = .array(inbox.filter { m in
                    guard m["status"].string == "open" else { return true }
                    return !retiredDecisions.contains(m["ev"].string) && !retiredActions.contains(m["act"].string)
                })
            }
            return s
        },
        SaveMigration("one-message-store") { state in
            var s = state
            var uid = s["uid"]?.int ?? 0
            var stored: [Message] = (s["inbox"]?.array ?? []).map { (m: JSONValue) -> Message in Message(raw: m.object) }
            var seen: Set<String> = []
            func key(_ m: Message) -> String { "\(m.week)|\(m.companyID)|\(NewsText.subject(m.title))" }
            stored = stored.filter { (m: Message) -> Bool in m.list == .inbox || seen.insert(key(m)).inserted }
            func convert(_ kind: String, _ from: String, _ title: String, _ tone: String, _ company: Int, _ week: Int, _ extra: [String: JSONValue] = [:]) {
                guard !title.isEmpty else { return }
                var m = Message(raw: extra)
                m.kind = kind; m.from = from; m.title = title; m.tone = tone.isEmpty ? "n" : tone; m.companyID = company
                m.status = "done"; m.week = week; m.isRead = true; m.route = .report
                guard seen.insert(key(m)).inserted else { return }
                uid += 1
                m.id = uid
                stored.append(m)
            }
            let known: Int = s["week"]?.int ?? 0
            for n in (s["news"]?.array ?? []).reversed() { convert(MessageKind.news, "News", n["t"].string, n["tone"].string, n["co"].int, n["w"].int) }
            if let pressState = s[StateKey.press] {
                for c in pressState["cand"].array {
                    convert(MessageKind.press, "The press", c["head"].string, "n", 0, c["w"].int, ["data": .object(["pri": .number(c["pri"].double)]), "body": c["deck"]])
                }
                var cleaned = pressState.object
                cleaned["cand"] = nil
                cleaned["seen"] = .number(Double(uid))
                s[StateKey.press] = .object(cleaned)
            }
            let reportStart: Int = uid
            if var report = s[StateKey.weekReport]?.object {
                let week: Int = report["w"]?.int ?? known
                for n in (report["ev"]?.array ?? []) { convert(MessageKind.note, "", n["t"].string, n["tone"].string, n["co"].int, week) }
                report["ev"] = nil
                report["fromID"] = .number(Double(reportStart))
                s[StateKey.weekReport] = .object(report)
            }
            stored.sort { (a: Message, b: Message) -> Bool in a.week != b.week ? a.week > b.week : a.id > b.id }
            s[StateKey.messages] = .array(stored.map { (m: Message) -> JSONValue in .object(m.raw) })
            s[StateKey.journalCursor] = .number(Double(uid))
            s["uid"] = .number(Double(uid))
            for k in ["inbox", "news", "feedD", "evj"] { s[k] = nil }
            return s
        },
        SaveMigration("unlist-business-sales") { state in
            var s = state
            let kinds: Set<String> = ["wholeBusiness", "businessShare"]
            if var world = s[StateKey.playerMarket]?.object {
                if var market = world["market"]?.object, let listings = market["listings"]?.array {
                    market["listings"] = .array(listings.filter { !kinds.contains($0["kind"].string) })
                    world["market"] = .object(market)
                }
                world["businessListings"] = .array([])
                s[StateKey.playerMarket] = .object(world)
            }
            if var online = s[StateKey.onlineSettlements]?.object {
                online["releases"] = nil
                s[StateKey.onlineSettlements] = .object(online)
            }
            s[StateKey.heldListings] = nil
            s[StateKey.computerTakes] = nil
            return s
        },
        SaveMigration("one-store-for-business-money") { state in
            var s = state
            var companies = s["cos"]?.array ?? []
            for i in companies.indices {
                var company = companies[i].object
                guard var activity = company["act"]?.object else { continue }
                activity["retained"] = nil
                activity["history"] = .array((activity["history"]?.array ?? []).map { month in
                    var m = month.object
                    m["ret"] = nil
                    return .object(m)
                })
                company["act"] = .object(activity)
                companies[i] = .object(company)
            }
            if s["cos"] != nil { s["cos"] = .array(companies) }
            return s
        },
        SaveMigration("pending-decisions-into-the-event-queue") { state in
            var s = state
            let messages: [Message] = (s[StateKey.messages]?.array ?? []).map { (m: JSONValue) -> Message in Message(raw: m.object) }
            let pending: [Message] = messages.filter { (m: Message) -> Bool in m.isPendingQuestion }.sorted { (a: Message, b: Message) -> Bool in a.id < b.id }
            let known: Set<Int> = Set((s[StateKey.eventQueue]?.array ?? []).map { (q: JSONValue) -> Int in q["id"].int })
            var queue: [JSONValue] = s[StateKey.eventQueue]?.array ?? []
            for m in pending where !known.contains(m.id) {
                queue.append(QueuedEvent(id: m.id, eventID: m.eventID, postedWeek: m.week, postedDay: m.arrivedDay ?? 0, expiresWeek: m.expiresWeek).json)
            }
            if !queue.isEmpty { s[StateKey.eventQueue] = .array(queue) }
            return s
        },
        SaveMigration("insurance-covers-reworked") { state in
            var s = state
            var companies = s["cos"]?.array ?? []
            for i in companies.indices {
                var company = companies[i].object
                if let held = company["ins"]?.object {
                    company["ins"] = .object(CoverMigration.held(held))
                }
                if let records = company["polNo"]?.object {
                    company["polNo"] = .object(CoverMigration.records(records, held: (state["cos"]?.array ?? [])[i]["ins"].object))
                }
                if let own = company["insOwn"]?.object {
                    company["insOwn"] = .object(CoverMigration.held(own))
                }
                companies[i] = .object(company)
            }
            if s["cos"] != nil { s["cos"] = .array(companies) }
            if let claims = s["clm"]?.array { s["clm"] = .array(claims.map(CoverMigration.claim)) }
            return s
        },
    ]
}

enum CoverMigration {
    static let shares: [String: [(cover: String, share: Double)]] = [
        "prop": [("fire", 0.7), ("theft", 0.3)], "stock": [("fire", 0.5), ("theft", 0.5)], "liab": [("claims", 0.6), ("injury", 0.4)],
        "prof": [("claims", 1)], "key": [("injury", 1)], "bi": [("closed", 1)], "cyber": [("cyber", 1)],
    ]

    static func held(_ old: [String: JSONValue]) -> [String: JSONValue] {
        var out: [String: JSONValue] = [:]
        for (product, on) in old where on.bool {
            for part in shares[product] ?? [] { out[part.cover] = 1 }
        }
        return out
    }

    static func records(_ old: [String: JSONValue], held: [String: JSONValue]) -> [String: JSONValue] {
        var parts: [String: [(record: JSONValue, share: Double)]] = [:]
        for product in held.keys.sorted() where held[product]?.bool == true {
            for part in shares[product] ?? [] { parts[part.cover, default: []].append((old[product] ?? .null, part.share)) }
        }
        var out: [String: JSONValue] = [:]
        for (cover, list) in parts {
            let known = list.map(\.record).filter { !$0.isNull }
            guard !known.isEmpty else { continue }
            var record: [String: JSONValue] = ["no": known.first { !$0["no"].string.isEmpty }?["no"] ?? .string("")]
            if let first = known.filter({ !$0["w"].isNull }).min(by: { $0["w"].int * 7 + $0["d"].int < $1["w"].int * 7 + $1["d"].int }) {
                record["w"] = first["w"]
                record["d"] = .number(Double(first["d"].int))
            }
            if let renewal = known.filter({ !$0["r"].isNull }).map({ $0["r"].int }).min() { record["r"] = .number(Double(renewal)) }
            if list.allSatisfy({ !$0.record["p"].isNull }) {
                record["p"] = .number(max(1, (list.reduce(0) { $0 + $1.record["p"].double * $1.share }).rounded()))
            }
            out[cover] = .object(record)
        }
        return out
    }

    static func claim(_ old: JSONValue) -> JSONValue {
        var claim = old
        let product = old["p"].string
        let title = old["t"].string
        let cover: String?
        switch product {
        case "prop": cover = "fire"
        case "stock": cover = title == "Stock stolen" ? "theft" : "fire"
        case "liab", "prof": cover = "claims"
        case "key": cover = "injury"
        case "bi": cover = "closed"
        default: cover = nil
        }
        if let cover { claim["p"] = .string(cover) }
        return claim
    }
}
