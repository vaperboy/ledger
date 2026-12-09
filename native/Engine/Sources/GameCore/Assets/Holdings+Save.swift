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
        guard let kind = AssetKind(rawValue: json["k"].string), let owner = OwnerRef(saved: json["o"].string) else { return nil }
        self.init(ref: AssetRef(kind: kind, id: json["id"].int), owner: owner,
                  usedBy: json["u"].isNull ? nil : json["u"].int, detail: json["d"].object)
    }

    var json: JSONValue {
        var o: [String: JSONValue] = ["k": .string(ref.kind.rawValue), "id": .number(Double(ref.id)), "o": .string(owner.saved)]
        if let usedBy { o["u"] = .number(Double(usedBy)) }
        if !detail.isEmpty { o["d"] = .object(detail) }
        return .object(o)
    }
}

extension OwnerRef {
    init?(saved text: String) {
        if text.hasPrefix("p:") { self = .player(String(text.dropFirst(2))); return }
        if text.hasPrefix("v:"), let id = Int(text.dropFirst(2)) { self = .venture(id); return }
        return nil
    }

    var saved: String {
        switch self {
        case .player(let name): return "p:" + name
        case .venture(let id): return "v:" + String(id)
        }
    }
}
