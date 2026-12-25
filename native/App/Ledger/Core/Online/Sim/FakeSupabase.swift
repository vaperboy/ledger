import Foundation

struct FakeSupabase: HTTPTransport {
    private let model = FakeSupabaseModel()

    func send(_ request: URLRequest) async throws -> (Data, Int) {
        let path = request.url?.path ?? ""
        let prefix = "/rest/v1/rpc/"
        guard path.hasPrefix(prefix) else { return (Data("{\"message\":\"unknown_action\"}".utf8), 404) }
        let name = String(path.dropFirst(prefix.count))
        let body = (request.httpBody.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }) ?? [:]
        let key = request.value(forHTTPHeaderField: "X-Ledger-Key") ?? (body["p_request"] as? String)
        return await model.answer(name, body, key: key)
    }
}

private actor FakeSupabaseModel {
    private let closing = ProcessInfo.processInfo.arguments.contains("-ui-sim-close")
    private let otherDevice = ProcessInfo.processInfo.arguments.contains("-ui-sim-other-device")
    private let started = Date()
    private var price = 1515
    private var liveCalls = 0
    private var accepted = false
    private var chat: [[String: Any]] = []
    private var seen: [String: String] = [:]
    private var clock: Double { Date().timeIntervalSince1970 }

    func answer(_ name: String, _ body: [String: Any], key: String?) -> (Data, Int) {
        if let key, let first = seen[key] { return (Data(first.utf8), 200) }
        let (text, status) = respond(name, body)
        guard status == 200 else { return (Data(text.utf8), status) }
        if let key {
            seen[key] = text.hasPrefix("{") ? "{\"replayed\":true," + text.dropFirst() : text
        }
        return (Data(text.utf8), 200)
    }

    private func profile(_ id: String, _ name: String, _ relation: String, seen: Double? = nil) -> String {
        "{\"id\":\"\(id)\",\"code\":\"\(id.uppercased())\",\"displayName\":\"\(name)\",\"avatarColour\":2,\"countryCode\":\"GB\",\"level\":7,\"badges\":[],\"privacy\":\"friends\",\"relation\":\"\(relation)\"" + (seen.map { ",\"lastSeen\":\($0)" } ?? "") + "}"
    }

    private func auctions() -> String {
        let t = clock
        func lot(_ id: String, _ def: String, _ amount: Int, _ seller: String) -> String {
            "{\"id\":\"\(id)\",\"bids\":[{\"at\":\(t - 30),\"amount\":\(amount),\"bidder\":\"sim-other\"}],\"defID\":\"\(def)\",\"value\":2000,\"buyNow\":4000,\"endsAt\":\(t + 3600),\"seller\":\"\(seller)\",\"serial\":7,\"status\":\"live\",\"reserve\":null,\"soldFor\":null,\"startsAt\":\(t - 60),\"extensions\":0,\"hasReserve\":false,\"minimumBid\":\(amount + 15),\"reserveMet\":true,\"startPrice\":1500,\"durationHours\":6}"
        }
        return "{\"me\":\"sim-me\",\"now\":\(t),\"names\":{\"sim-me\":\"You\",\"sim-other\":\"Bram Wells\"},\"settled\":[],\"auctions\":[" + lot("11111111-1111-4111-8111-111111111111", "abacus", price, "sim-other") + "," + lot("22222222-2222-4222-8222-222222222222", "seal", 20000, "sim-other") + "]}"
    }

    private func accepts(_ body: [String: Any], _ required: Set<String>, optional: Set<String> = []) -> Bool {
        let given = Set(body.keys)
        return required.isSubset(of: given) && given.isSubset(of: required.union(optional))
    }

    private func json(_ value: Any) -> String {
        (try? JSONSerialization.data(withJSONObject: value)).flatMap { String(data: $0, encoding: .utf8) } ?? "null"
    }

    private func leaderboard(_ scope: String) -> String {
        let rows: [(String, String, Double, Double)] = [("sim-f1", "Ada Moreau", 52000, 1800), ("sim-f2", "Kofi Mensah", 31000, -400), ("sim-f3", "Mara Ito", 18000, 900)]
        let shown = scope == "global" ? rows : (scope == "country" ? Array(rows.prefix(2)) : Array(rows.prefix(1)))
        return json(shown.map { (r: (String, String, Double, Double)) -> [String: Any] in
            ["playerID": r.0, "name": r.1, "week": 12, "netWorth": r.2, "tradingResult": r.3, "weekProfit": r.2 / 120]
        })
    }

    private func respond(_ name: String, _ body: [String: Any]) -> (String, Int) {
        switch name {
        case "heartbeat": return ("{\"now\":\(clock)}", 200)
        case "server_now": return ("\(clock)", 200)
        case "online_access": return ("{\"appleLinked\":true,\"appleRequired\":true,\"attested\":true,\"attestRequired\":true}", 200)
        case "launch_status": return ("{\"updateRequired\":false,\"maintenance\":false,\"message\":\"\",\"storeUrl\":\"\",\"minBuild\":0}", 200)
        case "report_crash": return ("null", 200)
        case "account_status": return ("{\"signedIn\":true,\"banned\":false}", 200)
        case "view_profile": return (profile("sim-me", "You", "none"), 200)
        case "my_friends":
            let incoming = accepted ? "[]" : "[{\"player\":" + profile("sim-req", "Ines Duarte", "incoming") + ",\"sentAt\":\"2026-01-01T10:00:00Z\"}]"
            let friends = [profile("sim-f1", "Ada Moreau", "friend", seen: clock), profile("sim-f2", "Kofi Mensah", "friend", seen: clock - 900)] + (accepted ? [profile("sim-req", "Ines Duarte", "friend")] : [])
            return ("{\"friends\":[" + friends.joined(separator: ",") + "],\"incoming\":\(incoming),\"outgoing\":[]}", 200)
        case "search_players": return ("[" + profile("sim-f3", "Mara Ito", "none") + "]", 200)
        case "send_friend_request": return ("{\"ok\":true}", 200)
        case "accept_friend_request": accepted = true; return ("{\"ok\":true}", 200)
        case "friend_activity": return ("[]", 200)
        case "friends_presence":
            return ("{\"now\":\(clock),\"friends\":[{\"playerID\":\"sim-f1\",\"lastSeen\":\(clock),\"online\":true},{\"playerID\":\"sim-f2\",\"lastSeen\":\(clock - 900),\"online\":false}]}", 200)
        case "read_leaderboards":
            guard accepts(body, ["p_scope"]), let scope = body["p_scope"] as? String, ["global", "city", "country"].contains(scope) else { return ("{\"message\":\"invalid_scope\"}", 400) }
            return (leaderboard(scope), 200)
        case "auctions_snapshot": return (auctions(), 200)
        case "place_bid", "run_once":
            if closing { return ("{\"message\":\"not_live\"}", 409) }
            let amount = (body["p_amount"] as? Int) ?? Int((body["p_amount"] as? Double) ?? 0)
            if amount == 1500 { return ("{\"message\":\"auction_low\"}", 409) }
            if amount > price { price = amount }
            return ("{\"ok\":true,\"price\":\(price)}", 200)
        case "market_browse", "market_mine": return ("[]", 200)
        case "request_status": return ("{\"status\":\"none\"}", 200)
        case "claim_device": return (otherDevice ? "{\"holder\":\"other\"}" : "{\"holder\":\"me\"}", 200)
        case "live_since":
            liveCalls += 1
            let due = Date().timeIntervalSince(started) >= 4 && liveCalls > 1
            let ev = due ? "[{\"id\":1,\"kind\":\"bid\",\"topic\":\"auctions\",\"at\":\(clock)}]" : "[]"
            return ("{\"events\":\(ev),\"cursor\":\(due ? 1 : 0)}", 200)
        case "chat_since":
            guard accepts(body, ["p_thread"], optional: ["p_after", "p_limit"]), let thread = body["p_thread"] as? String else { return ("{\"message\":\"function not found\"}", 404) }
            let after = (body["p_after"] as? Int) ?? 0
            let rows = chat.filter { ($0["thread"] as? String) == thread && ($0["id"] as? Int ?? 0) > after }.map { (m: [String: Any]) -> [String: Any] in
                ["id": m["id"] ?? 0, "sender": "sim-me", "kind": m["kind"] ?? "text", "body": m["body"] ?? "", "data": m["data"] ?? [String: Any](), "at": clock]
            }
            return (json(["messages": rows, "theirs": [String: Any]()]), 200)
        case "send_chat":
            guard accepts(body, ["p_thread", "p_kind", "p_body", "p_data", "p_request"]), let kind = body["p_kind"] as? String,
                  ["text", "offer", "figures", "payTrack", "vote"].contains(kind) else { return ("{\"message\":\"function not found\"}", 404) }
            var row = body
            row["id"] = chat.count + 1
            row["thread"] = body["p_thread"]
            row["kind"] = kind
            row["body"] = body["p_body"]
            row["data"] = body["p_data"]
            chat.append(row)
            return ("{\"id\":\(chat.count),\"at\":\(clock)}", 200)
        case "chat_read":
            guard accepts(body, ["p_thread", "p_upto"]) else { return ("{\"message\":\"function not found\"}", 404) }
            return ("null", 200)
        case "chat_unread": return ("[]", 200)
        default: return ("{\"message\":\"unknown_action\"}", 404)
        }
    }
}
