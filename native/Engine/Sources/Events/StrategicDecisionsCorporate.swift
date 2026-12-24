import Foundation
import GameCore
import Countries
import Finance
import Businesses

extension StrategicDecisions {
    static let localFamilies: Set<String> = ["svc", "venue", "retail", "prod", "logi", "project"]

    static func isLocalTrade(_ co: Company, _ data: GameData) -> Bool { localFamilies.contains(data.catalog[co.type]?.family ?? "") }
    static func marketKey(_ co: Company) -> String { co.type + "|" + co.cityID }
    static func scaled(_ s: GameState, _ co: Company, _ data: GameData, _ v: Double) -> Double {
        Currency(country: data.countries.resolve(co.countryCode, orHome: s.homeCountryCode), rates: ExchangeRates(drift: s.exchangeRates.values)).scaledPrice(v)
    }
    static func scaledHome(_ s: GameState, _ data: GameData, _ v: Double) -> Double {
        Currency(country: data.countries.resolve(s.homeCountryCode, orHome: s.homeCountryCode), rates: ExchangeRates(drift: s.exchangeRates.values)).scaledPrice(v)
    }
    static func isTycoon(_ s: GameState, _ data: GameData) -> Bool {
        liveCompanies(s, data).count >= 5
    }

    static func marketShares(_ s: GameState, data: GameData) -> [(key: String, companyID: Int, name: String, share: Double)] {
        var by: [String: [Company]] = [:]
        for c in s.companies where c.status == .open && c.type != "club" && isLocalTrade(c, data) { by[marketKey(c), default: []].append(c) }
        return by.keys.sorted().compactMap { key in
            guard let cs = by[key], let first = cs.first, let bd = data.catalog[first.type], let m = Optional(s.rest[StateKey.cityMarkets]?[key] ?? .null), !m.isNull else { return nil }
            let city = data.countries.city(first.cityID, preferring: first.countryCode)?.city
            let marketRev = max(1, (bd.normalDemand == 0 ? 1 : bd.normalDemand) * bd.ticket * (city?.demand ?? 1) * (m["n"].double + 1))
            return (key, first.id, first.name, cs.reduce(0) { $0 + $1.lastWeekRevenue } / marketRev)
        }
    }

    static func followUpCorporate(_ s: inout GameState, id: String, index k: Int, d: JSONValue, data: GameData, context fc: FinanceContext) {
        switch id {
        case "g_location_neg":
            if s.random.chance(0.5), let def = byID["g_location"] {
                var d2 = d; d2["disc"] = .number(d["disc"].double + 10)
                _ = fire(&s, def, companyIndex: k, data: data, context: fc, given: d2)
            } else { s.note("The site in \(d["cn"].string) went to someone else.", tone: "n", companyID: s.companies[k].id) }
        default: Misconduct.followUp(&s, id: id, index: k, d: d, data: data, context: fc)
        }
    }

    static func corporateDecisions() -> [Def] {
        var L: [Def] = []

        L.append(Def(id: "g_location", cls: "opp", stages: ["grow", "est"], w: 3, def: 2,
                     cond: { s, co, data in ebit12(co, s) > 0 && isLocalTrade(co, data) && (data.countries[co.countryCode]?.cities.count ?? 0) > 1 },
                     make: { s, i, data, _ in
                         let co = s.companies[i]
                         let cs = (data.countries[co.countryCode]?.cities ?? []).filter { $0.id != co.cityID && $0.id != "small" }
                         guard !cs.isEmpty else { return nil }
                         let c = cs[s.random.int(0, cs.count - 1)]
                         return .object(["city": .string(c.id), "cn": .string(c.name), "disc": .number(Double(s.random.int(10, 25)))]) },
                     title: { co, d, _ in "A good site for a second \(co.name) in \(d["cn"].string)" },
                     body: { co, d, _ in "A landlord in \(d["cn"].string) offers a site \(Figures.percentPoints(Double(d["disc"].int), decimals: 0)) below normal rent for the first two years if you sign soon. A second location would share your brand, but it ties up money and management time." },
                     opts: [
                        Opt(label: "Sign now", detail: "You sign the lease and pay the fit-out. It needs its own staff and equipment.") { s, x in
                            let co = s.companies[x.i], cityName = x.d["cn"].string
                            let listing = BusinessLocations.listings(s, businessID: co.id, cityID: x.d["city"].string, data: x.data).first
                            if let listing, BusinessLocations.open(&s, businessID: co.id, cityID: x.d["city"].string, listing: listing, data: x.data) == .ok {
                                s.note("\(co.name) has signed a site in \(cityName). It opens once it is fitted out, staffed and equipped.", tone: "good", companyID: co.id)
                            } else {
                                s.note("Could not open in \(cityName): the money or the permits are not there.", tone: "bad", companyID: co.id)
                            } },
                        Opt(label: "Negotiate an even better rent", detail: "They may give more, or rent it to someone else.") { s, x in later(&s, 3, "g_location_neg", x.i, x.d) },
                        Opt(label: "Wait until you have more cash", detail: "The site goes to someone else, maybe a rival.") { _, _ in }]))

        L.append(Def(id: "g_franinq", cls: "opp", stages: ["grow", "est"], w: 1, def: 2,
                     cond: { s, co, data in !co.value(CompanyKey.franchisor)["on"].bool && co.reputation > 60 && isLocalTrade(co, data) && ebit12(co, s) > 0 },
                     title: { co, _, _ in "An investor wants to run a \(co.name) of their own" },
                     body: { _, _, _ in "They would pay a fee and royalties to use your name and recipe in another city. Faster growth with their money, but less control over quality." },
                     opts: [Opt(label: "Look at franchising", detail: "Set up a franchise system in the company's Grow tab.") { _, _ in },
                            Opt(label: "Open your own branches instead", detail: "More control, your money.") { _, _ in },
                            Opt(label: "Not yet", detail: "Standardise first.") { _, _ in }]))

        L.append(Def(id: "t_pe", cls: "corp", w: 2, def: 2, global: true,
                     cond: { s, _, data in peTarget(s, data) != nil },
                     make: { s, _, data, _ in
                         guard let c = peTarget(s, data) else { return nil }
                         return .object(["c": .number(Double(c.id)), "n": .string(c.name), "v": .number((value(c, s, data) * 1.2 / 1000).rounded() * 1000)]) },
                     title: { _, d, _ in "Private equity wants control of \(d["n"].string)" },
                     body: { _, d, cur in "A private equity firm values \(d["n"].string) at \(cur.amount(d["v"].double)) and wants 60%. You would cash in now and keep 40%, but they would run it their way and sell within five years." },
                     opts: [
                        Opt(label: "Sell them 60%", detail: "") { s, x in
                            guard let ci = s.companyIndex(x.d["c"].int) else { return }
                            let c = s.companies[ci], amt = jsRound(x.d["v"].double * 0.6 * c.ownership / 100)
                            Payments.ownerReceivesSale(&s, from: c, amount: amt, gain: amt * 0.7, label: "Sold 60% of \(c.name) to private equity")
                            let who = Funding.fundName(&s, countryCode: c.countryCode, data: x.data, suffix: "Equity")
                            let sold = Int(saturating: (Double(CapTable.table(c).you) * 0.6).rounded())
                            CapTable.sellFromYou(&s, ci, shares: sold, to: who, paid: amt, extra: ["k27": "exit", "sat": 65])
                            Funding.addBoardSeats(&s, ci, 2) },
                        Opt(label: "Offer them 25% instead", detail: "They may accept a minority stake.") { s, x in
                            guard let ci = s.companyIndex(x.d["c"].int), s.random.chance(0.5) else { s.note("They only wanted control.", tone: "n"); return }
                            let c = s.companies[ci], amt = jsRound(x.d["v"].double * 0.25 * c.ownership / 100)
                            Payments.ownerReceivesSale(&s, from: c, amount: amt, gain: amt * 0.7, label: "Sold 25% of \(c.name)")
                            let who = Funding.fundName(&s, countryCode: c.countryCode, data: x.data, suffix: "Equity")
                            let sold = Int(saturating: (Double(CapTable.table(c).you) * 0.25).rounded())
                            CapTable.sellFromYou(&s, ci, shares: sold, to: who, paid: amt, extra: ["k27": "growth", "sat": 60])
                            Funding.addBoardSeats(&s, ci, 1) },
                        Opt(label: "Say no", detail: "") { _, _ in }]))

        L.append(Def(id: "t_antitrust", cls: "crisis", w: 2, tone: "bad", from: "Competition authority", def: 1, global: true,
                     cond: { s, _, data in marketShares(s, data: data).contains { $0.share > 0.35 } },
                     make: { s, _, data, _ in
                         guard let m = marketShares(s, data: data).first(where: { $0.share > 0.35 }) else { return nil }
                         return .object(["k": .string(m.key), "c": .number(Double(m.companyID)), "n": .string(m.name), "s": .number(m.share)]) },
                     pre: { s, x in
                         let a = scaled(s, s.companies[x.i], x.data, 60000)
                         _ = Payments.companyPays(&s, companyID: x.d["c"].int, amount: a, category: "oth", label: "Lawyers: competition case") },
                     title: { _, d, _ in "The competition authority investigates \(d["n"].string)" },
                     body: { _, d, _ in "You hold about \(Figures.percent(d["s"].double, decimals: 0)) of the market. The authority wants to know whether you use that position against customers and rivals. Legal costs have started." },
                     opts: [
                        Opt(label: "Offer to sell part of the business", detail: "Sell this company to end the case.") { s, x in
                            if let ci = s.companyIndex(x.d["c"].int), s.companies[ci].status == .open {
                                _ = CompanySale.complete(&s, companyIndex: ci, buyer: "Competitor", price: jsRound(value(s.companies[ci], s, x.data) * s.random.range(0.92, 1.08)), data: x.data, context: x.fc)
                            } },
                        Opt(label: "Accept conditions", detail: "No price cuts or acquisitions in this market for a year.") { s, x in
                            if let ci = s.companyIndex(x.d["c"].int) {
                                var f = s.companies[ci].value(CompanyKey.flags); f["ac27"] = .number(Double(s.week + 52)); s.companies[ci].set(CompanyKey.flags, f)
                                if s.companies[ci].priceLevel < 0 { s.companies[ci].priceLevel = 0 }
                            } },
                        Opt(label: "Fight it", detail: "More legal costs; a fine of several % of sales if you lose.") { s, x in
                            guard let ci = s.companyIndex(x.d["c"].int) else { return }
                            let c = s.companies[ci]
                            _ = Payments.companyPays(&s, companyID: c.id, amount: scaled(s, c, x.data, 150000), category: "oth", label: "Lawyers: competition case")
                            if s.random.chance(0.45) {
                                let k = x.fc.country(of: c, s)
                                let wk = EventEngine.context(for: c, state: s, data: x.data, country: k).wk
                                _ = Payments.companyPays(&s, companyID: c.id, amount: wk * 52 * 0.04, category: "fine", label: "Competition fine")
                            } else { s.note("The authority closed the case against \(c.name).", tone: "good", companyID: c.id) } }]))

        L.append(Def(id: "t_activist", cls: "corp", w: 2, def: 1, global: true,
                     cond: { s, _, data in activistTarget(s, data) != nil },
                     make: { s, _, data, _ in
                         guard let c = activistTarget(s, data), let h = c.value("holders").array.filter({ $0["pct"].double >= 10 }).max(by: { $0["pct"].double < $1["pct"].double }) else { return nil }
                         return .object(["c": .number(Double(c.id)), "n": .string(c.name), "h": h["name"], "p": h["pct"]]) },
                     title: { _, d, _ in "\(d["h"].string) pushes for changes at \(d["n"].string)" },
                     body: { _, d, _ in "\(d["h"].string) (\(Figures.percentPoints(d["p"].double, decimals: 1))) wants higher dividends and lower costs, and says so to the other owners." },
                     opts: [
                        Opt(label: "Adopt their plan", detail: "50% of profit as dividends, and a cost review.") { s, x in
                            guard let ci = s.companyIndex(x.d["c"].int) else { return }
                            s.companies[ci].set(CompanyKey.dividendPolicy, "mid"); addMod(&s, ci, "cogsup", 0.98, 26); mood(&s, ci, -5); satisfy(&s, ci, 12) },
                        Opt(label: "Meet them halfway", detail: "25% as dividends.") { s, x in
                            guard let ci = s.companyIndex(x.d["c"].int) else { return }
                            s.companies[ci].set(CompanyKey.dividendPolicy, "low"); satisfy(&s, ci, 5) },
                        Opt(label: "Oppose them", detail: "What happens depends on how many shares they can rally.") { s, x in
                            guard let ci = s.companyIndex(x.d["c"].int) else { return }
                            satisfy(&s, ci, -10)
                            if Shareholders.outside(s.companies[ci]) > 50 { s.companies[ci].set(CompanyKey.dividendPolicy, "mid"); s.note("The other owners outvoted you: \(s.companies[ci].name) now pays out half its profit.", tone: "bad", companyID: s.companies[ci].id) } }]))

        L.append(Def(id: "c_US_vc", cls: "cty", cc: CountryEvents.country(ofDecision: "US_vc"), w: 2, def: 2,
                     cond: { s, co, data in
                         let k = Currency(country: data.countries.resolve(co.countryCode, orHome: s.homeCountryCode), rates: ExchangeRates(drift: s.exchangeRates.values))
                         let c = data.countries.resolve(co.countryCode, orHome: s.homeCountryCode)
                         let wk = EventEngine.context(for: co, state: s, data: data, country: c).wk
                         return co.ownership > 80 && s.week - co.foundedWeek < 156 && wk * 52 > k.scaledPrice(2e6) },
                     make: { s, i, data, _ in .object(["v": .number((value(s.companies[i], s, data) * 1.6 / 1000).rounded() * 1000)]) },
                     title: { co, _, _ in "Venture capital wants to invest in \(co.name)" },
                     body: { co, d, cur in "A fund values \(co.name) at \(cur.amount(d["v"].double)) and wants 20% in new shares. Money to grow fast, a board seat for them, and less of the company for you." },
                     opts: [
                        Opt(label: "Take the money", detail: "") { s, x in
                            let c = s.companies[x.i], amt = jsRound(x.d["v"].double * 0.2 / 0.8)
                            Payments.companyReceives(&s, companyID: c.id, amount: amt, category: nil, label: "Venture capital")
                            let who = Funding.fundName(&s, countryCode: c.countryCode, data: x.data, suffix: "Ventures")
                            CapTable.issue(&s, x.i, newShares: CapTable.sharesForPercent(20, total: CapTable.table(c).total), to: who, paid: amt, extra: ["k27": "growth", "sat": 65])
                            Funding.addBoardSeats(&s, x.i, 1) },
                        Opt(label: "Borrow instead", detail: "Keep the shares, take on debt.") { s, x in
                            let c = s.companies[x.i], k = x.fc.country(of: c, s)
                            let wk = EventEngine.context(for: c, state: s, data: x.data, country: k).wk
                            let nw = Valuation.netWorth(s, trades: x.data.catalog).total
                            _ = Banking.take(kind: "cons", amount: (wk * 52 * 0.2 / 1000).rounded() * 1000, termMonths: 60, state: &s, netWorth: nw, context: x.fc) },
                        Opt(label: "Grow on your own profits", detail: "") { _, _ in }]))
        return L
    }

    static func peTarget(_ s: GameState, _ data: GameData) -> Company? {
        liveCompanies(s, data).map { s.companies[$0] }.filter { ebit12($0, s) > scaled(s, $0, data, 1e6) && $0.ownership >= 90 }
            .max { value($0, s, data) < value($1, s, data) }
    }
    static func activistTarget(_ s: GameState, _ data: GameData) -> Company? {
        liveCompanies(s, data).map { s.companies[$0] }.first { $0.value("holders").array.contains { $0["pct"].double >= 10 } }
    }
    static func satisfy(_ s: inout GameState, _ i: Int, _ d: Double) {
        var list = s.companies[i].value(CompanyKey.shareholders).array
        for k in list.indices { list[k]["sat"] = .number(clamp((list[k]["sat"].isNull ? 60 : list[k]["sat"].double) + d, 0, 100)) }
        s.companies[i].set(CompanyKey.shareholders, .array(list))
    }
}
