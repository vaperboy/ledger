import Foundation
import GameCore
import Countries
import Employees
import Finance

public struct CarDealerRow: Sendable, Identifiable, Equatable {
    public enum Status: String, Sendable { case inStock, onOrder, reserved }
    public var id: Int
    public var status: Status
    public var brand: String
    public var title: String
    public var body: String
    public var listPrice: Double
    public var cost: Double
    public var askingPrice: Double
    public var weeks: Int
    public var profit: Double { askingPrice - cost }
    public var profitPercent: Double { cost > 0 ? profit / cost * 100 : 0 }
}

public struct CarDealerOffer: Sendable, Identifiable, Equatable {
    public var id: String { brandID + ":" + modelID }
    public var brandID: String
    public var brandName: String
    public var modelID: String
    public var modelName: String
    public var body: String
    public var fuel: String
    public var listPrice: Double
    public var cost: Double
    public var leadWeeks: Int
}

public struct CarDealerSale: Sendable, Equatable {
    public var title: String
    public var body: String
    public var price: Double
    public var cost: Double
    public var week: Int
    public var profit: Double { price - cost }
}

public struct CarDealerMonth: Sendable, Equatable {
    public var sold = 0
    public var profit = 0.0
    public var recent: [CarDealerSale] = []
    public init() {}
}

public enum CarDealer {
    public static let tradeID = "cardealer"
    static let m2PerSpace = 60.0
    static let holding = 0.0012
    static let depreciation = 0.003
    static let looks = 3
    static let onOrderTake = 0.8
    static let monthWeeks = 4
    static let recentSales = 3

    public static func spaces(_ s: GameState, _ co: Company, _ bd: Trade) -> Int {
        let m2 = s.premises(of: co).squareMetres
        let base = m2 > 0 ? m2 : bd.premisesM2 * co.size
        return max(1, Int(base / m2PerSpace))
    }

    public static func listTicket(_ co: Company, _ bd: Trade, _ s: GameState, _ data: GameData) -> Double {
        Pricing.ticket(co, bd, World(state: s, data: data), withItems: false)
    }

    static func wantedCars(_ s: GameState, _ co: Company, _ bd: Trade, demand D: Double) -> Int {
        max(3, min(Int(Double(spaces(s, co, bd)) * 0.75), Int(saturating: (D * 6).rounded(.up))))
    }

    public static func stockBudget(_ co: Company, _ bd: Trade, _ s: GameState, _ data: GameData) -> Double {
        let w = World(state: s, data: data)
        let cars = wantedCars(s, co, bd, demand: DemandModel.compute(co, bd, w).customers)
        return jsRound(Double(cars) * listTicket(co, bd, s, data) * (1 - CarBrands.distributorMargin))
    }

    public static func carsInShowroom(_ co: Company) -> Int { co.value(CompanyKey.carDealer)["cars"].array.count }
    public static func carsOnOrder(_ co: Company) -> Int { co.value(CompanyKey.carDealer)["orders"].array.count }
    public static func spacesFree(_ s: GameState, _ co: Company, _ bd: Trade) -> Int { max(0, spaces(s, co, bd) - carsInShowroom(co) - carsOnOrder(co)) }

    public static func hasBuyer(_ state: GameState, _ co: Company) -> Bool {
        state.staff(of: co).contains { $0.role == "buyer" } || (co.managerID != nil && co.status == .open)
    }

    static func buyerEdge(_ co: Company, _ s: GameState, _ data: GameData) -> Double {
        let roles = data.catalog.tables.salesRoles
        var best = co.managerID != nil ? 40.0 : 0
        for m in s.staff(of: co) where m.role == "buyer" { best = max(best, StaffModel.skill(m, person: s.people[m.id], salesRoles: roles)) }
        return best / 100 * 0.012
    }

    static func list(_ model: CarModel, _ co: Company, _ bd: Trade, _ s: GameState, _ data: GameData) -> Double {
        Currency.nicePrice(listTicket(co, bd, s, data) * model.factor)
    }

    public static func offers(_ co: Company, _ s: GameState, _ data: GameData) -> [CarDealerOffer] {
        guard let bd = data.catalog[tradeID] else { return [] }
        let con = CarBrandContract.active(co, s, data)
        let edge = buyerEdge(co, s, data)
        let brands = con.map { [$0.brand] } ?? CarBrands.forCountry(co.countryCode)
        let margin = con?.margin ?? (CarBrands.distributorMargin + edge)
        let lead = CarBrands.leadWeeks(brandContract: con != nil)
        return brands.flatMap { b in
            b.models.map { m -> CarDealerOffer in
                let l = list(m, co, bd, s, data)
                return CarDealerOffer(brandID: b.id, brandName: b.name, modelID: m.id, modelName: m.name, body: m.body, fuel: m.fuel, listPrice: l,
                                      cost: jsRound(l * (1 - margin)), leadWeeks: (lead.0 + lead.1 + 1) / 2)
            }
        }
    }

    public static func supplierName(_ co: Company) -> String {
        if let b = CarBrandContract.brandID(co), let brand = CarBrands.brand(b) { return brand.name }
        return CarBrands.distributorName
    }

    static func brandStrength(_ id: String) -> Double { CarBrands.brand(id)?.strength ?? 60 }

    public static func rows(_ co: Company, week: Int) -> [CarDealerRow] {
        let cd = co.value(CompanyKey.carDealer)
        let cars = cd["cars"].array.map { c -> CarDealerRow in
            CarDealerRow(id: c["id"].int, status: .inStock, brand: c["b"].string, title: c["name"].string, body: bodyOf(c), listPrice: c["list"].double, cost: c["cost"].double,
                         askingPrice: c["ask"].isNull ? c["list"].double : c["ask"].double, weeks: max(0, week - c["wk"].int))
        }
        let orders = cd["orders"].array.map { o -> CarDealerRow in
            CarDealerRow(id: o["id"].int, status: o["res"].bool ? .reserved : .onOrder, brand: o["b"].string, title: o["name"].string, body: bodyOf(o), listPrice: o["list"].double,
                         cost: o["cost"].double, askingPrice: o["list"].double, weeks: max(0, o["due"].int - week))
        }
        return cars + orders
    }

    public static func month(_ co: Company, week: Int) -> CarDealerMonth {
        let cd = co.value(CompanyKey.carDealer)
        var out = CarDealerMonth()
        for w in cd["weeks"].array where week - w["wk"].int <= monthWeeks {
            out.sold += w["n"].int
            out.profit += w["p"].double
        }
        out.recent = cd["sales"].array.map { c in
            CarDealerSale(title: c["name"].string, body: c["body"].string, price: c["price"].double, cost: c["cost"].double, week: c["wk"].int)
        }.filter { week - $0.week <= monthWeeks }
        return out
    }

    static func logSales(_ cd: inout JSONValue, _ sales: [CarDealerSale], week: Int) {
        guard !sales.isEmpty else { return }
        var weeks = cd["weeks"].array.filter { week - $0["wk"].int < monthWeeks }
        weeks.append(.object(["wk": .number(Double(week)), "n": .number(Double(sales.count)), "p": .number(sales.reduce(0) { $0 + $1.profit })]))
        cd["weeks"] = .array(weeks)
        let newest: [JSONValue] = sales.reversed().prefix(recentSales).map { c in
            .object(["name": .string(c.title), "body": .string(c.body), "price": .number(c.price), "cost": .number(c.cost), "wk": .number(Double(c.week))])
        }
        cd["sales"] = .array(Array((newest + cd["sales"].array).prefix(recentSales)))
    }

    static func bodyOf(_ c: JSONValue) -> String { CarBrands.brand(c["b"].string)?.models.first { $0.id == c["m"].string }?.body ?? "" }

    public static func order(_ s: inout GameState, companyID: Int, brandID: String, modelID: String, data: GameData) -> String? {
        guard let i = s.companyIndex(companyID), s.companies[i].type == tradeID, let bd = data.catalog[tradeID] else { return "Only a vehicle dealership orders cars." }
        let co = s.companies[i]
        guard co.status == .open else { return "The dealership is not open." }
        guard spacesFree(s, co, bd) > 0 else { return "No free space: the showroom and lot are full (\(spaces(s, co, bd)) spaces, cars on order count)." }
        if let b = CarBrandContract.brandID(co), b != brandID { return "Your brand contract with \(CarBrands.brand(b)?.name ?? b) means cars can only be ordered from the brand." }
        guard let offer = offers(co, s, data).first(where: { $0.brandID == brandID && $0.modelID == modelID }) else { return "That car is not on offer." }
        placeOrder(&s, i, offer)
        return nil
    }

    static func placeOrder(_ s: inout GameState, _ i: Int, _ offer: CarDealerOffer) {
        let id = s.makeID()
        var r = HashedRandom("cdlead:\(s.seed):\(s.companies[i].id):\(id)")
        let lead = CarBrands.leadWeeks(brandContract: CarBrandContract.isActive(s.companies[i]))
        let weeks = lead.0 + Int(r.next() * Double(lead.1 - lead.0 + 1))
        var cd = s.companies[i].value(CompanyKey.carDealer)
        var orders = cd["orders"].array
        orders.append(.object(["id": .number(Double(id)), "b": .string(offer.brandID), "m": .string(offer.modelID), "name": .string(offer.brandName + " " + offer.modelName),
                               "list": .number(offer.listPrice), "cost": .number(offer.cost), "due": .number(Double(s.week + min(lead.1, weeks)))]))
        cd["orders"] = .array(orders)
        s.companies[i].set(CompanyKey.carDealer, cd)
    }

    public static func setAsk(_ s: inout GameState, companyID: Int, carID: Int, price: Double) -> Bool {
        guard let i = s.companyIndex(companyID), s.companies[i].type == tradeID, price.isFinite, price > 0 else { return false }
        var cd = s.companies[i].value(CompanyKey.carDealer)
        var cars = cd["cars"].array
        guard let k = cars.firstIndex(where: { $0["id"].int == carID }) else { return false }
        cars[k]["ask"] = .number(price)
        cd["cars"] = .array(cars)
        s.companies[i].set(CompanyKey.carDealer, cd)
        return true
    }

    static func accept(_ ratio: Double) -> Double { 1 / (1 + exp((ratio - 1.03) / 0.05)) }

    static func ask(_ c: JSONValue) -> Double { c["ask"].isNull ? c["list"].double : c["ask"].double }

    static func priceRatio(_ c: JSONValue) -> Double {
        let fair = c["fair"].isNull ? c["list"].double : c["fair"].double
        return ask(c) / max(1, fair * (0.92 + brandStrength(c["b"].string) / 100 * 0.16))
    }

    public static func shoppers(_ s: GameState, _ co: Company, data: GameData) -> Double {
        guard co.status == .open, let bd = data.catalog[tradeID] else { return 0 }
        return DemandModel.compute(co, bd, World(state: s, data: data)).customers
    }

    public static func looking(_ s: GameState, _ co: Company, data: GameData) -> [Int: Double] {
        let demand = shoppers(s, co, data: data)
        let cd = co.value(CompanyKey.carDealer)
        let cars = cd["cars"].array
        let open = cd["orders"].array.filter { !$0["res"].bool }
        let pool = cars.count + open.count
        guard demand > 0, pool > 0 else { return [:] }
        let seen = demand * min(1, Double(looks) / Double(pool))
        var out: [Int: Double] = [:]
        for c in cars where !c["rsv"].bool { out[c["id"].int] = seen * accept(priceRatio(c)) }
        for o in open { out[o["id"].int] = seen * accept(priceRatio(o)) * onOrderTake }
        return out
    }

    static func week(_ s: inout GameState, _ i: Int, _ bd: Trade, _ data: GameData) -> CompanyWeek.WeekContext {
        let w = World(state: s, data: data)
        var co = s.companies[i]
        let id = co.id
        let D = DemandModel.compute(co, bd, w).customers
        let cap = CapacityModel.compute(co, bd, w).capacity
        var rnd = HashedRandom("cdeal:\(s.seed):\(s.week):\(id)")
        CarBrandContract.week(&s, i, bd, data)
        if co.status == .open, hasBuyer(s, s.companies[i]) { autoOrder(&s, i, bd, data, demand: D, random: &rnd) }
        deliver(&s, i, data: data)
        co = s.companies[i]
        var dd = co.value(CompanyKey.carDealer)
        var list = dd["cars"].array
        var shoppers = Int(D)
        if rnd.next() < D - Double(Int(D)) { shoppers += 1 }
        var units = 0.0, rev = 0.0, cogs = 0.0
        var sold: [CarDealerSale] = []
        let room = Int(saturating: cap.rounded(.down)) + (rnd.next() < cap - cap.rounded(.down) ? 1 : 0)
        @discardableResult
        func sell(_ k: Int) -> Bool {
            let c = list[k]
            let price = ask(c)
            s.companies[i] = co
            let r = DealerAddons.apply(&s, companyID: id, sale: DealerSale(key: "cd:\(c["id"].int)", price: price, car: .new(title: c["name"].string)), data: data)
            co = s.companies[i]
            guard r.saleCompleted else { return false }
            list.remove(at: k)
            rev += price; cogs += c["cost"].double; units += 1
            CarBrandContract.recordSale(&co, brand: c["b"].string, list: c["list"].double)
            sold.append(CarDealerSale(title: c["name"].string, body: bodyOf(c), price: price, cost: c["cost"].double, week: s.week))
            return true
        }
        for k in list.indices.reversed() where list[k]["rsv"].bool && Int(units) < room {
            if rnd.next() < accept(priceRatio(list[k])) { if !sell(k) { list[k] = JSONValue.object(list[k].object.filter { $0.key != "rsv" }) } } else { list[k] = JSONValue.object(list[k].object.filter { $0.key != "rsv" }) }
        }
        var orders = dd["orders"].array
        for _ in 0..<shoppers where Int(units) < room {
            let open = orders.indices.filter { !orders[$0]["res"].bool }
            let pool = list.count + open.count
            guard pool > 0 else { break }
            var best = -1, bestRatio = Double.infinity
            for _ in 0..<min(looks, pool) {
                let n = min(pool - 1, Int(rnd.next() * Double(pool)))
                let c = n < list.count ? list[n] : orders[open[n - list.count]]
                let r = priceRatio(c)
                if r < bestRatio { bestRatio = r; best = n }
            }
            guard best >= 0, rnd.next() < accept(bestRatio) * (best < list.count ? 1 : onOrderTake) else { continue }
            if best < list.count { _ = sell(best) } else { orders[open[best - list.count]]["res"] = .bool(true) }
        }
        for k in list.indices where s.week - list[k]["wk"].int > 13 { list[k]["fair"] = .number(list[k]["fair"].double * (1 - depreciation)) }
        co.inventory = max(0, co.inventory - cogs)
        dd = co.value(CompanyKey.carDealer)
        dd["cars"] = .array(list)
        dd["orders"] = .array(orders)
        logSales(&dd, sold, week: s.week)
        co.set(CompanyKey.carDealer, dd)
        let hold = co.inventory * holding
        var books = co.activity
        books.add("cogs", hold)
        s.books.add("cogs", hold)
        co.activity = books
        s.bills.add("other", by: co.id, hold)
        s.companies[i] = co
        DealerAddons.weekly(&s, companyIndex: i, data: data)
        let util = cap > 0 ? units / cap : 0
        var ctx = CompanyWeek.WeekContext(units: units, rev: rev, cogs: cogs, D: D, cap: cap, util: util, price: units > 0 ? rev / units : 0, paidDuringWeek: 0)
        ctx.cogsIsAccounting = true
        return ctx
    }

    static func vehicleGood(modelID: String, brandID: String) -> GoodID {
        let body = CarBrands.brand(brandID)?.models.first { $0.id == modelID }?.body ?? ""
        return GoodID(rawValue: body == "truck" ? "van" : "car")
    }

    static func deliver(_ s: inout GameState, _ i: Int, data: GameData) {
        let id = s.companies[i].id
        var cd = s.companies[i].value(CompanyKey.carDealer)
        var orders = cd["orders"].array
        var cars = cd["cars"].array
        var k = 0
        var delivered = 0.0
        while k < orders.count {
            let o = orders[k]
            let good = vehicleGood(modelID: o["m"].string, brandID: o["b"].string)
            let factor = min(1, GoodsFlow.supplyFactor(s, s.companies[i], good: good, World(state: s, data: data)))
            let cost = jsRound(o["cost"].double * factor)
            if o["due"].int <= s.week, s.cash >= cost {
                AccountingLedger.note(category: "cogs", label: "New car delivered: \(o["name"].string)")
                let fromSupplier = GoodsFlow.consumeLine(&s, companyIndex: i, good: good, valueAtReference: GoodsFlow.tradePrice(good, s.companies[i], World(state: s, data: data)), express: false, World(state: s, data: data))
                Ledger.moveRaw(&s, -max(0, cost - fromSupplier.stock), businessID: id)
                s.companies[i].inventory += cost
                var car: [String: JSONValue] = ["id": o["id"], "b": o["b"], "m": o["m"], "name": o["name"], "list": o["list"], "cost": .number(cost), "wk": .number(Double(s.week)), "fair": o["list"]]
                if o["res"].bool { car["rsv"] = .bool(true) }
                cars.append(.object(car))
                delivered += 1
                orders.remove(at: k)
            } else { k += 1 }
        }
        cd["orders"] = .array(orders)
        cd["cars"] = .array(cars)
        s.companies[i].set(CompanyKey.carDealer, cd)
        if delivered > 0 {
            let w = World(state: s, data: data)
            let known = s.companies[i].num(GoodsFlow.weeklyValueKey) * 0.85
            s.companies[i].set(GoodsFlow.weeklyValueKey, .number(max(known, delivered * GoodsFlow.tradePrice(GoodID(rawValue: "car"), s.companies[i], w))))
        }
    }

    static func autoOrder(_ s: inout GameState, _ i: Int, _ bd: Trade, _ data: GameData, demand D: Double, random rnd: inout HashedRandom) {
        let co = s.companies[i]
        let want = wantedCars(s, co, bd, demand: D)
        let have = carsInShowroom(co) + carsOnOrder(co)
        guard have < want else { return }
        let menu = offers(co, s, data)
        guard !menu.isEmpty else { return }
        for _ in 0..<min(2, want - have) {
            let cur = s.companies[i]
            guard spacesFree(s, cur, bd) > 0 else { return }
            let pick = menu[min(menu.count - 1, Int(rnd.next() * Double(menu.count)))]
            guard s.cash > pick.cost * 2 else { return }
            placeOrder(&s, i, pick)
        }
    }
}
