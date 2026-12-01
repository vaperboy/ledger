import Foundation
import Countries

enum MBSample {
    static let currency: Currency = Currency(country: (try! CountryBook.bundled()).countries.first { $0.currencyCode == "GBP" }!, rates: ExchangeRates())

    static let chart: [Double] = (0..<30).map { (i: Int) -> Double in
        let t: Double = Double(i) / 29
        return 16_280_000 + 27_103 * (t + 0.06 * sin(3 * Double.pi * t) * (1 - t))
    }

    static let week: [Double?] = [1200, 3283, nil, nil, nil, nil, nil]

    static func bankCard(amount: Double) -> MBBankCardSummary {
        MBBankCardSummary(label: "Net worth", amount: amount, currency: currency, changeMonth: 28_000, changeWeek: 4_483,
                          numberLine: "2 COMPANIES  \u{2022}\u{2022}\u{2022}\u{2022}  LEVEL 25", holder: "Alex", holderCaption: "HOLDER",
                          expCaption: "EXP", expText: "12/27",
                          spoken: "Net worth, 16,307,103 pounds, up 28,000 pounds in 30 days")
    }

    static let faces: [String] = ["c12", "m7"]

    static let look = AvatarLook()

    static let trades: [String] = ["trade.bank", "trade.airline", "trade.bakery"]

    static let logo: MBArtKey = .cell(sheet: "logos", cell: "l001")

    static let heroFamilies: [String] = ["venue", "retail", "svc", "prod", "logi", "project", "rent", "fin", "energy", "club"]

    private static let heroRows: [String: (trade: String, kind: String, picture: String, label: String, centre: String, caption: String, fraction: Double)] = [
        "venue": ("cafe", "Café · London", "kitchen-large", "Covers served", "84", "of 120 today", 0.7),
        "retail": ("kiosk", "Kiosk · Leeds", "shop-small", "Shelves full", "62%", "until the next delivery", 0.62),
        "svc": ("cleaning", "Cleaning · Bristol", "home-medium", "Hours booked", "48%", "of the week's capacity", 0.48),
        "prod": ("bakery", "Bakery · York", "kitchen-large", "Line running", "73%", "of capacity last week", 0.73),
        "logi": ("trucking", "Trucking · Hull", "warehouse-large", "Vehicles out", "6", "of 8 vehicles", 0.75),
        "project": ("construction", "Construction · Derby", "home-medium", "Jobs on site", "3", "crew 55% busy", 0.55),
        "rent": ("resrent", "Rentals · Bath", "home-large", "Let", "9", "of 11 flats", 0.82),
        "fin": ("bank", "Bank · Edinburgh", "office-large", "Book in use", "58%", "of deposits and capital lent", 0.58),
        "energy": ("power", "Power · Cardiff", "yard-large", "Output", "66%", "of 40 MW", 0.66),
        "club": ("club", "Football club · Leeds", "gym-large", "Stadium full", "91%", "last home match", 0.91),
    ]

    static func tradeHero(_ family: String) -> MBTradeHeroSummary {
        let row = heroRows[family] ?? heroRows["venue"]!
        return MBTradeHeroSummary(
            companyID: 1, routeKey: "company-1-" + family, name: "Harbour " + row.trade.capitalized, kindLine: row.kind,
            picture: .cell(sheet: "premises", cell: row.picture), crest: .file("trade." + row.trade),
            status: .ok, statusText: "Open", lightsOff: false, worth: 1_284_000, currencyCode: "GBP",
            gaugeLabel: row.label, gaugeFraction: row.fraction, gaugeCentre: row.centre, gaugeCaption: row.caption,
            gaugeTone: .brass, hasGaugeData: true)
    }

    static var tradeHeroClosed: MBTradeHeroSummary {
        var summary = tradeHero("venue")
        summary.status = .closed
        summary.statusText = "Closed"
        summary.lightsOff = true
        return summary
    }

    static func objectVan(_ phase: MBObjectCard.Phase) -> MBObjectCard {
        let needs = phase == .needsService
        return MBObjectCard(
            picture: .cell(sheet: "items", cell: "van_box"), name: "Box van", detail: "3 on the road",
            gauge: MBObjectGauge(value: 0.62, label: "Wear", tone: needs ? .caution : .brass),
            statusText: needs ? "Needs service" : (phase == .servicing ? "Servicing" : "Ready"),
            statusState: needs ? .tight : .ok, phase: phase)
    }
}
