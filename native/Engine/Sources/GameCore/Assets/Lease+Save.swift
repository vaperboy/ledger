extension Lease {
    init?(json: JSONValue) {
        guard let landlord = OwnerRef(saved: json["l"].string), let tenant = OwnerRef(saved: json["t"].string),
              let kind = AssetKind(rawValue: json["bk"].string) else { return nil }
        self.init(id: json["id"].int, building: AssetRef(kind: kind, id: json["b"].int), landlord: landlord, tenant: tenant,
                  monthlyRent: json["rent"].double, termMonths: json["term"].int, startDay: json["s"].int, nextRentDueDay: json["due"].int,
                  missedPayments: json["miss"].int, arrears: json["arr"].double,
                  noticeGivenBy: LeaseSide(rawValue: json["nb"].string), endsOnDay: json["end"].isNull ? nil : json["end"].int)
    }

    var json: JSONValue {
        var o: [String: JSONValue] = ["id": .number(Double(id)), "bk": .string(building.kind.rawValue), "b": .number(Double(building.id)),
                                      "l": .string(landlord.saved), "t": .string(tenant.saved), "rent": .number(monthlyRent), "term": .number(Double(termMonths)),
                                      "s": .number(Double(startDay)), "due": .number(Double(nextRentDueDay)), "miss": .number(Double(missedPayments))]
        if arrears != 0 { o["arr"] = .number(arrears) }
        if let noticeGivenBy { o["nb"] = .string(noticeGivenBy.rawValue) }
        if let endsOnDay { o["end"] = .number(Double(endsOnDay)) }
        return .object(o)
    }
}
