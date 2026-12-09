extension Holdings {
    init(json: JSONValue) {
        self.init(records: json.array.compactMap { HoldingRecord(json: $0) })
    }

    var json: JSONValue {
        .array(records.map { $0.json })
    }
}

extension HoldingRecord {
    init?(json: JSONValue) {
        guard let kind = AssetKind(rawValue: json["k"].string), let owner = Self.owner(json["o"].string) else { return nil }
        self.init(ref: AssetRef(kind: kind, id: json["id"].int), owner: owner,
                  usedBy: json["u"].isNull ? nil : json["u"].int, detail: json["d"].object)
    }

    var json: JSONValue {
        var o: [String: JSONValue] = ["k": .string(ref.kind.rawValue), "id": .number(Double(ref.id)), "o": .string(Self.text(owner))]
        if let usedBy { o["u"] = .number(Double(usedBy)) }
        if !detail.isEmpty { o["d"] = .object(detail) }
        return .object(o)
    }

    private static func text(_ owner: OwnerRef) -> String {
        switch owner {
        case .player(let name): return "p:" + name
        case .venture(let id): return "v:" + String(id)
        }
    }

    private static func owner(_ text: String) -> OwnerRef? {
        if text.hasPrefix("p:") { return .player(String(text.dropFirst(2))) }
        if text.hasPrefix("v:"), let id = Int(text.dropFirst(2)) { return .venture(id) }
        return nil
    }
}
