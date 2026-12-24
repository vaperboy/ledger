import Foundation
import GameCore
import Countries
import Finance

public enum PriceMoves {
    static let discountMax: [String: Int] = [
        "cons": 15, "tutor": 30, "carclean": 30, "photo": 25, "handy": 15, "cleaning": 20, "webdev": 15, "mktg": 15, "barber": 25, "drivsk": 15,
        "physio": 10, "pets": 25, "foodtruck": 30, "cafe": 30, "restaurant": 25, "nightclub": 20, "gym": 40, "hotel": 40, "fun": 30, "kiosk": 25,
        "boutique": 40, "webshop": 40, "grocery": 25, "hardware": 30, "cardealer": 10, "event": 10, "bakery": 30, "brewery": 20, "furniture": 30,
        "factory": 10, "taxi": 15, "courier": 20, "airline": 40, "parking": 20,
        "pharmacy": 10, "optician": 20, "vet": 15, "nursery": 5, "carehome": 5, "florist": 30, "butcher": 25, "bookshop": 15, "jeweller": 25, "bikeshop": 25,
        "phonerepair": 25, "pub": 25, "icecream": 30, "cinema": 20, "theatre": 20, "recycling": 15, "moving": 20, "solar": 15, "printer": 20,
    ]

    public static func maxDiscount(_ type: String) -> Int { discountMax[type] ?? 0 }
    public static func discountOptions(_ type: String) -> [Int] { [10, 15, 20, 25, 30, 40].filter { $0 <= maxDiscount(type) } }

    static func addModifier(_ s: inout GameState, _ i: Int, key: String, multiplier m: Double, weeks: Double) {
        var mods = s.companies[i].value(CompanyKey.modifiers).array
        mods.append(.object(["k": .string(key), "m": .number(m), "w": .number(jsRound(weeks))]))
        s.companies[i].set(CompanyKey.modifiers, .array(mods))
    }

    public static func weekly(_ s: inout GameState, data: GameData) {
        for i in s.companies.indices where s.companies[i].status == .open {
            foldPriceLevelIntoProducts(&s, i, data: data)
            let co = s.companies[i]
            let base = data.balance.priceMultiplier(level: co.priceLevel)
            let pref = co.value(CompanyKey.referencePrice).isNull ? base : co.num(CompanyKey.referencePrice)
            s.companies[i].set(CompanyKey.referencePrice, jsRound((pref + (base - pref) * 0.18) * 10000) / 10000)
            SalesItems.weeklyTick(&s, i)
            ItemModels.weeklyTick(&s, i, data: data)
            ItemHooks.weekly(&s, i, data: data)
            if co.flag("inflHold") { s.companies[i].set("ig", co.num("ig", 1) * pow(1 + s.economy.inflation, 1.0 / 52)) }
            var hist = co.value("ph16").array
            hist.append(.array([.number(Double(s.week)), .number(jsRound(base * 1000) / 1000)]))
            if hist.count > 10 { hist.removeFirst(hist.count - 10) }
            s.companies[i].set("ph16", .array(hist))
            let c = co.value(CompanyKey.campaign)
            guard !c.isNull else { continue }
            if Double(s.week) < c["end"].double {
                var cw = co.value("cw16").array
                cw.append(.number(Double(s.week)))
                if cw.count > 20 { cw.removeFirst(cw.count - 20) }
                s.companies[i].set("cw16", .array(cw))
                var h = HashedRandom("\(s.seed):fake:\(s.week):\(co.id)")
                if c["fake"].double > 0, !c["caught"].bool, h.next() < 0.2 {
                    var camp = c; camp["caught"] = true; s.companies[i].set(CompanyKey.campaign, camp)
                    let cur = World(state: s, data: data).currency(co)
                    let fine = (cur.scaledPrice(40000) * clamp(co.size, 0.5, 3) / 1000).rounded() * 1000
                    Payments.companyPays(&s, companyID: co.id, amount: fine, category: "fine", label: "Consumer authority: misleading discount")
                    s.companies[i].reputation = clamp(s.companies[i].reputation - 3, 0, 100)
                    s.addMessage(from: "Consumer authority", title: "Misleading sale at \(co.name)",
                                 body: "Your \(Figures.percentPoints(Double(c["pct"].int), decimals: 0)) off was measured against a price you raised \(c["fake"].int) weeks before. The before-price must be the price of the last 30 days. Fine: \(cur.amount(fine)).",
                                 companyID: co.id, tone: "bad")
                }
            } else {
                if let bd = data.catalog[co.type], ["retail", "venue", "prod"].contains(bd.family) {
                    addModifier(&s, i, key: "dem", multiplier: 1 - c["pct"].double / 100 * 0.35, weeks: 1)
                }
                s.note("The \(Figures.percentPoints(Double(c["pct"].int), decimals: 0)) discount at \(co.name) has ended.", tone: "n", companyID: co.id)
                s.companies[i].set(CompanyKey.campaign, .null)
            }
        }
    }

    public static func raisedWeeksAgo(_ co: Company, week: Int, balance: Balance) -> Int {
        let now = balance.priceMultiplier(level: co.priceLevel)
        var w = 99
        for h in co.value("ph16").array where week - h[0].int <= 4 && now / max(0.01, h[1].double) - 1 > 0.03 { w = min(w, week - h[0].int) }
        return w == 99 ? 0 : max(1, w)
    }

    public static func recentCut(_ co: Company, week: Int, balance: Balance) -> Double {
        let now = balance.priceMultiplier(level: co.priceLevel)
        var mx = 0.0
        for h in co.value("ph16").array where week - h[0].int <= 6 { mx = max(mx, h[1].double / now - 1) }
        return mx
    }

    public static func startCampaign(_ s: inout GameState, companyID: Int, percent: Int, weeks: Int, data: GameData) -> String? {
        guard let i = s.companyIndex(companyID), s.companies[i].status == .open else { return "Only an open company can run a discount." }
        guard maxDiscount(s.companies[i].type) >= percent, percent > 0 else { return "This trade does not discount that deep." }
        guard Pricing.discount(s.companies[i], s.week) == 0 else { return "A discount is already running." }
        let rose = raisedWeeksAgo(s.companies[i], week: s.week, balance: data.balance)
        s.companies[i].set(CompanyKey.campaign, .object(["pct": .number(Double(percent)), "end": .number(Double(s.week + weeks)), "w0": .number(Double(s.week)), "fake": .number(Double(rose))]))
        return nil
    }

    public static let stepUpFactor = 1.06
    public static let stepDownFactor = 0.94

    public static func canStep(_ co: Company, _ bd: Trade, up: Bool) -> Bool {
        SalesItems.canScalePrices(co, bd, by: up ? stepUpFactor : stepDownFactor)
    }

    @discardableResult
    public static func step(_ s: inout GameState, companyID: Int, up: Bool, data: GameData) -> Bool {
        SalesItems.scaleAllPrices(&s, companyID: companyID, by: up ? stepUpFactor : stepDownFactor, data: data)
    }

    static func foldPriceLevelIntoProducts(_ s: inout GameState, _ i: Int, data: GameData) {
        let co = s.companies[i]
        guard co.priceLevel != 0, co.value(CompanyKey.flags)["pw"].isNull, co.value(CompanyKey.flags)["match27"].isNull else { return }
        SalesItems.scaleAllPrices(&s, companyID: co.id, by: data.balance.priceMultiplier(level: co.priceLevel), data: data)
        s.companies[i].priceLevel = 0
        s.companies[i].set(CompanyKey.referencePrice, 1)
    }

    static func guess(_ v: Double, key: String, analyst k: MarketMap.Knowledge, unit: Double, sign: Bool, seed: Int, week: Int) -> String {
        var h = HashedRandom("\(seed):g16:\(key):\(k.id):\(week / 4)")
        let a = h.next(), b = h.next()
        let off = (a - 0.5) * 2 * (1 - k.skill) * unit * 2.2 * (b < k.skill ? 0.4 : 1), w = unit * (0.35 + (1 - k.skill) * 2)
        func f(_ x: Double) -> String { (sign && x > 0 ? "+" : x < 0 ? "−" : "") + "\(Figures.percent(abs(x), decimals: 0))" }
        return f(v + off - w / 2) + " to " + f(v + off + w / 2)
    }
}
