import Foundation
import GameCore
import Countries
import Employees
import Finance

public enum CompanyWeek {
    public static func isSupported(_ bd: Trade) -> Bool {
        if RentalFinance.handles(bd) { return true }
        return ["svc", "venue", "retail", "prod", "logi", "project", "energy", "club"].contains(bd.family)
    }

    static func standing(_ s: inout GameState, _ i: Int, _ bd: Trade, demand: Double, capacity: Double, utilisation: Double, data: GameData) {
        var co = s.companies[i]
        let target = min(99, QualityModel.target(co, bd, utilisation: utilisation == 0 ? 0.5 : utilisation, World(state: s, data: data)) + Ambitions.qualityBonus(s, data))
        co.quality += (target - co.quality) * 0.18
        co.reputation = clamp(co.reputation + (co.quality - co.reputation) * 0.025 - ((demand > capacity * 1.25 && capacity > 0) ? 0.08 : 0), 0, 100)
        s.companies[i] = co
    }

    package static func sellsByDemand(_ bd: Trade) -> Bool {
        isSupported(bd) && !["project", "energy", "club"].contains(bd.family) && !FarmFactory.handles(bd.id) && !RentalFinance.handles(bd) && !Brokers.handles(bd)
            && !SpecialFamilies.handles(bd) && bd.id != UsedCarDealer.tradeID && bd.id != CarDealer.tradeID
    }

    public static func run(_ s: inout GameState, companyIndex i: Int, data: GameData, marketing: MarketingTables) {
        let co = s.companies[i]
        guard co.status.isLive, let bd = data.catalog[co.type], isSupported(bd) else { return }

        var weekFigures = co.activity
        weekFigures.startWeek()
        s.companies[i].activity = weekFigures
        s.companies[i].set(CompanyKey.modifiers, .array(co.value(CompanyKey.modifiers).array.compactMap {
            var m = $0; m["w"] = .number($0["w"].double - 1); return m["w"].double > 0 ? m : nil
        }))
        Documents.weekly(&s, companyIndex: i, data: data)
        Stores.weekly(&s, companyIndex: i, data: data)
        Satisfaction.closeIfNobodyWorks(&s, i, bd)

        switch s.companies[i].status {
        case .setup: setupWeek(&s, i, bd, data)
        case .closed: closedWeek(&s, i, bd, data)
        case .open:
            openWeek(&s, i, bd, data, marketing)
            Satisfaction.regularsReturn(&s, i, data.balance.closure)
        default: break
        }
        Satisfaction.complaintsWeek(&s, i, bd, data: data)
        Satisfaction.wordOfMouth(&s, i, bd)
        Satisfaction.knownByUse(&s, i, bd, data: data)
        if s.companies[i].status == .open {
            Satisfaction.buzzWeek(&s, i)
            Satisfaction.reachCap(&s, i, data: data)
            Reviews.weekly(&s, i, bd, data: data)
            if !FarmFactory.handles(bd.id) {
                KeyAccounts.weekly(&s, i, bd, data: data)
                SalesWays.weekly(&s, i, bd, data: data)
                VolumeContracts.weekly(&s, i, bd, data: data)
                PrivateDeals.weekly(&s, i, bd, data: data)
                BusinessRequests.weekly(&s, i, bd, data: data)
            }
            CustomerMix.closeWeek(&s, i, bd)
            if bd.family == "project" { ProjectWeek.afterWeek(&s, i, bd, data: data) }
        }
    }

    static func madeWeek(_ s: inout GameState, _ i: Int, _ bd: Trade) -> WeekContext {
        let co = s.companies[i]
        let sales = FarmFactory.made(co)
        var capacity = 0.0
        var used = 0.0
        var possible = 0.0
        for line in FarmFactory.lines(s, companyID: co.id) {
            guard let recipe = GoodsUse.catalogue?.recipe(line.recipeID) else { continue }
            let batches = FarmFactory.machineCapacity(s, line: line, recipe: recipe)
            capacity += Double(batches) * recipe.outputs.reduce(0) { $0 + $1.quantity }
            possible += Double(batches)
            used += Double(line.lastBatches)
        }
        let price = sales.units > 0 ? sales.revenue / sales.units : 0
        let context = WeekContext(units: sales.units, rev: sales.revenue, cogs: sales.cost, D: sales.units, cap: capacity, util: possible > 0 ? min(1, used / possible) : 0, price: price, paidDuringWeek: sales.revenue)
        var next = s.companies[i]
        next.raw[FarmFactory.madeKey] = nil
        next.lastWeek = WeekResult(units: context.units, revenue: context.rev, accountRevenue: 0, cogs: context.cogs, demand: context.D, capacity: context.cap, utilization: context.util, bottleneck: nil)
        var books = next.activity
        books.addUnits(context.units)
        books.addCustomers(context.D)
        next.activity = books
        var history: [JSONValue] = next.value(CompanyKey.weekHistory).array
        history.append(.object(["w": .number(Double(s.week)), "D": .number(context.D), "cap": .number(context.cap), "u": .number(context.units)]))
        next.set(CompanyKey.weekHistory, .array(Array(history.suffix(8))))
        s.companies[i] = next
        return context
    }

    static func adviserFees(_ s: inout GameState, _ i: Int, data: GameData) {
        let w = World(state: s, data: data)
        Payments.companyPays(&s, companyID: s.companies[i].id, amount: CompanyCosts.filings(s.companies[i], w), category: "acc", label: "Filings and bookkeeping")
        Advisers.weekly(&s, i)
    }

    static func setupWeek(_ s: inout GameState, _ i: Int, _ bd: Trade, _ data: GameData) {
        CompanyCosts.rent(&s, companyIndex: i, data: data)
        adviserFees(&s, i, data: data)
        OpeningChecklist.tryAutoOpen(&s, companyIndex: i, data: data)
    }

    public static func closedWeek(_ s: inout GameState, _ i: Int, _ bd: Trade, _ data: GameData) {
        CompanyCosts.rent(&s, companyIndex: i, data: data)
        adviserFees(&s, i, data: data)
        Satisfaction.regularsDrift(&s, i, bd, data.balance.closure)
        let fixed = bd.fixedWeekly * pow(s.companies[i].size, 0.6) * 0.5
        Payments.companyPays(&s, companyID: s.companies[i].id, amount: fixed, category: "oth", note: "Looking after the closed business")
        CompanyCosts.leaseInstalments(&s, companyIndex: i, data: data)
        if !s.companies[i].value("subPause").bool {
            for (_, rec) in s.equipmentRecords(of: s.companies[i].id).object.sorted(by: { $0.key < $1.key }) where !rec["sub"].isNull {
                Payments.companyPays(&s, companyID: s.companies[i].id, amount: rec["sub"]["fee"].double * 12 / 52, category: "oth", label: "Software plan")
            }
        }
        let total = s.companies[i].num("closeTot", s.companies[i].num(CompanyKey.closedWeeksLeft))
        let left = s.companies[i].num(CompanyKey.closedWeeksLeft)
        CompanyCosts.wages(&s, companyIndex: i, bd, data: data, factor: (total - left) < 2 ? 1 : 0.4)
        s.companies[i].set(CompanyKey.closedWeeksLeft, left - 1)
        if left - 1 <= 0 {
            s.companies[i].status = .open
            s.note("\(s.companies[i].name) reopens.", tone: "good", companyID: s.companies[i].id)
        }
    }

    static func openWeek(_ s: inout GameState, _ i: Int, _ bd: Trade, _ data: GameData, _ marketing: MarketingTables) {
        if FarmFactory.handles(bd.id) {
            let ctx = madeWeek(&s, i, bd)
            weekEnd(&s, i, bd, ctx, data: data, marketing: marketing)
            return
        }
        if RentalFinance.handles(bd) {
            let ctx = RentalFinance.week(&s, i, bd, data: data)
            book(&s, i, bd, ctx, data: data)
            weekEnd(&s, i, bd, ctx, data: data, marketing: marketing)
            return
        }
        if bd.id == UsedCarDealer.tradeID {
            let ctx = UsedCarDealer.week(&s, i, bd, data)
            book(&s, i, bd, ctx, data: data)
            weekEnd(&s, i, bd, ctx, data: data, marketing: marketing)
            return
        }
        if bd.id == CarDealer.tradeID {
            let ctx = CarDealer.week(&s, i, bd, data)
            book(&s, i, bd, ctx, data: data)
            weekEnd(&s, i, bd, ctx, data: data, marketing: marketing)
            return
        }
        if Brokers.handles(bd) {
            let ctx = Brokers.week(&s, i, bd, data)
            book(&s, i, bd, ctx, data: data)
            weekEnd(&s, i, bd, ctx, data: data, marketing: marketing)
            return
        }
        if bd.family == "project" || SpecialFamilies.handles(bd) {
            let ctx = bd.family != "project" ? SpecialFamilies.week(&s, i, bd, data)
                : ProjectModel.isDeveloper(bd)
                ? ProjectDeveloper.week(&s, i, bd, data: data, context: FinanceContext(countries: data.countries, trades: data.catalog))
                : ProjectWeek.closeWeek(&s, i, bd, data: data)
            book(&s, i, bd, ctx, data: data)
            weekEnd(&s, i, bd, ctx, data: data, marketing: marketing)
            return
        }
        let (dm, cp, ticketPrice, availability): (DemandResult, CapacityResult, Double, Double) = {
            let w = World(state: s, data: data)
            let co = s.companies[i]
            return (DemandModel.compute(co, bd, w), CapacityModel.compute(co, bd, w), Pricing.ticket(co, bd, w), GoodsFlow.availability(s, co, bd, w))
        }()
        var D = dm.customers * availability
        D -= ExternalSupply.replacedDemand(s, s.companies[i], demand: D)
        let potential = dm.potential * availability
        let cap = cp.capacity
        var price = ticketPrice
        if bd.hasTrait("rateIdx") { price *= s.economy.freight }
        var units: Double
        var paidDuringWeek = 0.0
        if DailyTrade.tradesDaily(s.companies[i], bd) {
            let close = DailyTrade.closeWeek(&s, companyIndex: i, bd, demand: D, capacity: cap, price: price, data: data)
            units = close.units
            price = close.averagePrice
            paidDuringWeek = close.cashAlreadyTaken
        } else {
            units = min(D, cap)
            units = max(0, min(cap, units * (1 + s.random.gauss() * salesNoise)))
            units = unitsForSpecialModels(&s, i, bd, demand: D, capacity: cap, units: units, data: data)
            units = jsRound(min(units, cap) * 10) / 10
        }
        D = max(D, 0)
        var util = cap > 0 ? units / cap : 0
        var ctx0Util = util
        var rev = units * price
        var co = s.companies[i]
        let managerQ = co.managerID != nil ? ManagerModel.quality(co, bd, people: s.people) : 0.5
        let w = World(state: s, data: data)
        let costRate = costRate(co, bd, w, state: s)
        let acctOrders = KeyAccounts.orders(co, bd, consumerDemand: D, businessBase: potential, capacity: cap, units: units, price: price, costRate: costRate)
        var walkInRev = rev
        if acctOrders.units > 0 {
            let keep = units > 0 ? acctOrders.walkInUnits / units : 1
            walkInRev = rev * keep
            units = acctOrders.walkInUnits + acctOrders.units; rev = walkInRev + acctOrders.revenue; D += acctOrders.demand
            ctx0Util = cap > 0 ? units / cap : 0
            KeyAccounts.record(&s, i, acctOrders, price: price)
        }
        var cogs = (acctOrders.units > 0 ? walkInRev + acctOrders.units * price : rev) * costRate / Pricing.markup(co, bd, w)
        if acctOrders.units > 0 { cogs *= 1 - 0.05 * acctOrders.units / max(1, units) }
        let goodsValue = cogs * (GoodsFlow.plan(co)?.share ?? 0)
        cogs -= goodsValue
        let goodsUsed = GoodsFlow.consume(&s, companyIndex: i, valueNeeded: goodsValue, availability: availability, w)
        let goodsCost = goodsUsed.stock
        s.companies[i].inventory = max(0, s.companies[i].inventory - goodsCost)
        cogs += goodsUsed.open
        if !WholeUnits.isMeasured(bd) {
            let whole = WholeUnits.settle(&s.companies[i], units: units)
            let scale = units > 0 ? whole / units : 0
            rev *= scale; walkInRev *= scale; cogs *= scale; util *= scale; ctx0Util *= scale
            units = whole
        }
        SalesItems.recordWeek(&s, companyIndex: i, bd, units: units, w)
        let weekPremises = s.premises(of: co)
        if let loc = weekPremises.location, loc < 1, !Competition.isFootTraffic(weekPremises.kind ?? "") {
            cogs += rev * (1 - loc) * 0.6
        }
        if let perish = bd.trait("perish"), !Shelf.bakesDaily(bd) { cogs += rev * perish * (1 + max(0, 0.85 - util) * 2.2) * (co.managerID != nil ? 1.2 - 0.5 * managerQ : 1) }
        cogs += congestionCost(s, co, bd, util: ctx0Util)
        if let shrink = bd.trait("shrink") {
            cogs += rev * shrink * (co.value(CompanyKey.flags)["secure"].bool ? 0.5 : 1) * RoleEffects.shrinkFactor(s, co) * (1 + co.value(CompanyKey.flags)["shrinkUp"].double)
        }
        if let ota = bd.trait("ota") { cogs += rev * ota * Knobs.effect(co, bd, "ota", w) }
        if bd.hasTrait("excise") { cogs += units * 8.5 * w.country(co).costIndex * w.inflationIndex }
        var ctx = WeekContext(units: units, rev: rev, cogs: cogs, D: D, cap: cap, util: util, price: price, paidDuringWeek: paidDuringWeek)
        ctx.goodsCost = goodsCost
        ctx.goodsHandled = true
        ctx.bottleneck = cp.bottleneck?.label
        ctx.outage = cp.outage?.note
        ctx.acct = acctOrders.perAccount.filter { $0.units > 0 }.map { (id: $0.id, rev: $0.units * price * $0.pm) }
        applyFamilyPost(&s, i, bd, &ctx, data: data)
        ctx.cogs *= ItemHooks.cogsFactor(s, companyID: co.id, data: data)
        ctx.cogs += goodsCost
        rev = ctx.rev; cogs = ctx.cogs
        co = s.companies[i]
        book(&s, i, bd, ctx, data: data)
        weekEnd(&s, i, bd, ctx, data: data, marketing: marketing)
    }

    static let congestionStart = 0.85
    static let congestionRate = 0.18
    static let congestionFamilyShare: [String: Double] = ["venue": 1, "svc": 1]
    static let bookedTrades: Set<String> = ["law", "acctfirm", "cons", "mktg", "webdev", "tutor", "drivsk", "physio", "dental", "security", "gamestudio", "optician", "vet"]
    static func congestionCost(_ state: GameState, _ co: Company, _ bd: Trade, util: Double) -> Double {
        guard let share = congestionFamilyShare[bd.family], util > congestionStart, !bookedTrades.contains(bd.id) else { return 0 }
        let crew = bd.standardStaff.reduce(0) { $0 + $1.count } * co.size
        let team = state.staff(of: co)
        let crowded = team.isEmpty ? 0 : max(0, Double(team.count) - crew) / Double(team.count)
        let payroll = (team.reduce(0) { $0 + $1.monthlyWage * $1.partTimeShare } + state.managerWage(ofBusiness: co.id)) * 12 / 52
        return share * payroll * crowded * congestionRate * min(1, max(0, util - congestionStart) / (1 - congestionStart))
    }

    static func costRate(_ co: Company, _ bd: Trade, _ w: World, state s: GameState) -> Double {
        let managerQ = co.managerID != nil ? ManagerModel.quality(co, bd, people: s.people) : 0.5
        var costRate = (bd.costOfSales + Knobs.effect(co, bd, "c", w, sum: true)) * (co.managerID != nil ? 1.04 - 0.08 * managerQ : 1)
            * DemandModel.modifier(co, "price") * DemandModel.modifier(co, "cogsup")
        if bd.family == "project" { costRate /= (w.balance.priceLevelByTrade[bd.id] ?? 1).squareRoot() }
        if bd.family != "prod" && bd.family != "project" { costRate *= 0.7 + 0.3 * s.economy.materials }
        if let fuel = bd.trait("fuel") { costRate += fuel * (s.economy.fuel - 1) }
        return max(0.01, costRate)
    }

    static let salesNoise = 0.045
    static let defectWeeks = 26

    struct WeekContext {
        var units: Double, rev: Double, cogs: Double, D: Double, cap: Double, util: Double, price: Double
        var paidDuringWeek: Double
        var cogsIsAccounting = false
        var stockChange = 0.0
        var goodsCost = 0.0
        var goodsHandled = false
        var retentionHeld: [Int: Double] = [:]
        var retentionReleased: [Int] = []
        var acct: [(id: Int, rev: Double)] = []
        var bottleneck: String?
        var outage: String?
    }

    static func unitsForSpecialModels(_ s: inout GameState, _ i: Int, _ bd: Trade, demand D: Double, capacity cap: Double, units u: Double, data: GameData) -> Double {
        var co = s.companies[i]
        if bd.family == "venue" && bd.hasTrait("sub") {
            var fm = co.value(CompanyKey.tradeModel)
            let churn0 = (bd.trait("churn") ?? 0)
            if !(cap > 0) {
                let M0 = fm["memb"].isNull ? 0 : fm["memb"].double
                let flagChurn = co.value(CompanyKey.flags)["churnUp"].isNull ? 1 : co.value(CompanyKey.flags)["churnUp"].double
                fm["memb"] = .number(max(0, M0 * (1 - churn0 * (1.5 - co.quality / 100) * flagChurn * 2)))
                co.set(CompanyKey.tradeModel, fm); s.companies[i] = co
                return 0
            }
            let t = min(D, cap)
            var M = fm["memb"].isNull ? t * 0.2 : fm["memb"].double
            let flagChurn = co.value(CompanyKey.flags)["churnUp"].isNull ? 1 : co.value(CompanyKey.flags)["churnUp"].double
            let churn = churn0 * (1.5 - co.quality / 100) * flagChurn
            M += (t - M) * 0.065 - M * churn
            M = max(0, min(M, cap))
            fm["memb"] = .number(M)
            co.set(CompanyKey.tradeModel, fm); s.companies[i] = co
            let economy = 1 + (SharedEconomy.demand(s, countryCode: co.countryCode) - 1) * data.balance.sensitivity(trade: bd.id, family: bd.family)
            return M * min(1, economy)
        }
        return u
    }

    static func applyFamilyPost(_ s: inout GameState, _ i: Int, _ bd: Trade, _ ctx: inout WeekContext, data: GameData) {
        var co = s.companies[i]
        let w = World(state: s, data: data)
        let costIndex = w.country(co).costIndex
        switch bd.family {
        case "retail", "prod":
            if bd.family == "retail", bd.hasTrait("ecom") {
                let ret = (bd.trait("returns") ?? 0) * Knobs.effect(co, bd, "r", w) * (co.quality < 50 ? 1.2 : 1)
                let lost = ctx.rev * ret * 0.7
                ctx.rev -= lost
                ctx.cogs += ctx.units * 52 * costIndex * DemandModel.modifier(co, "cogsup") + ctx.units * ret * 28 * costIndex
            }
            if bd.family == "prod", let subsidy = bd.trait("subsidy"), ctx.rev > 0 {
                Payments.companyReceives(&s, companyID: co.id, amount: ctx.rev * subsidy, category: "rev", label: "Agricultural support")
            }
        case "venue":
            if let variance = bd.trait("variance") {
                let risk = Knobs.effect(co, bd, "risk", w)
                let sd = variance * (risk == 0 ? 1 : risk) / max(0.2, ctx.units / 100).squareRoot()
                let f = clamp(1 + s.random.gauss() * sd, 0.05, 3)
                var fm = co.value(CompanyKey.tradeModel); fm["vol"] = .number(risk == 0 ? 1 : risk); fm["lastHold"] = .number(f)
                co.set(CompanyKey.tradeModel, fm)
                s.companies[i] = co
                ctx.rev *= f
            }
        default: break
        }
    }

    static func book(_ s: inout GameState, _ i: Int, _ bd: Trade, _ ctx0: WeekContext, data: GameData) {
        var ctx = ctx0
        if !ctx.goodsHandled, !ctx.cogsIsAccounting { CircleBuying.apply(&s, i, bd, &ctx, data: data) }
        var co = s.companies[i]
        let rev = jsRound(ctx.rev), cogs = jsRound(ctx.cogs)
        let city = CityWork.displace(&co, takings: rev)
        if city > 0 {
            let contracted = ctx.acct.reduce(0) { $0 + $1.rev } + ctx.retentionHeld.values.reduce(0, +)
            let beyondWalkIns = city - max(0, rev - contracted)
            if beyondWalkIns > 0, contracted > 0 {
                let kept = max(0, contracted - beyondWalkIns) / contracted
                ctx.acct = ctx.acct.map { (id: $0.id, rev: $0.rev * kept) }
                ctx.retentionHeld = ctx.retentionHeld.mapValues { $0 * kept }
            }
        }
        var books = co.activity
        books.add("rev", rev - city)
        books.add("cogs", cogs - jsRound(ctx.stockChange))
        books.addUnits(ctx.units)
        books.addCustomers(ctx.D)
        s.books.add("rev", rev - city)
        s.books.add("cogs", cogs - jsRound(ctx.stockChange))
        if ctx.stockChange != 0 { co.inventory += jsRound(ctx.stockChange) }
        co.lastWeek = WeekResult(units: ctx.units, revenue: rev, accountRevenue: jsRound(ctx.acct.reduce(0) { $0 + $1.rev }), cogs: cogs, demand: ctx.D, capacity: ctx.cap, utilization: ctx.util, bottleneck: ctx.bottleneck)
        if let out = ctx.outage { co.lastWeek.outage = out }
        var hist: [JSONValue] = co.value(CompanyKey.weekHistory).array
        hist.append(.object(["w": .number(Double(s.week)), "D": .number(ctx.D), "cap": .number(ctx.cap), "u": .number(ctx.units)]))
        co.set(CompanyKey.weekHistory, .array(Array(hist.suffix(8))))
        let invoiced = CustomerMix.invoicedShare(bd)
        let cashShare = 1 - invoiced
        let gross = rev - city
        co.activity = books
        InvoiceBook.sendDrafts(&s.bills, business: co.id, week: s.week)
        s.companies[i] = co
        var acctInvoices: [(id: Int, amount: Double, due: Int, late: Int, bad: Bool)] = []
        var acctInvoiced = 0.0
        if !ctx.acct.isEmpty && rev > 0 {
            let list = co.value(CompanyKey.keyAccounts).array
            for a in ctx.acct {
                let relationship = list.first { $0["id"].int == a.id }?["rel"].double ?? 0
                let late = CustomerPayments.lateness(s, companyID: co.id, accountID: a.id, relationship: relationship)
                var h = HashedRandom("\(s.seed):cbad:\(s.week):\(co.id):\(a.id)")
                let odds = 0.012 * (s.economy.demand < 0.97 ? 2 : 1)
                acctInvoiced += a.rev
                acctInvoices.append((a.id, jsRound(a.rev), s.week + bd.paymentTermsWeeks + late, late, h.next() < odds))
            }
        }
        var heldCash = 0.0, heldCredit = 0.0
        for (_, net) in ctx.retentionHeld.sorted(by: { $0.key < $1.key }) {
            heldCash += net * cashShare
            heldCredit += net * invoiced
        }
        Payments.companyReceives(&s, companyID: co.id, amount: gross * cashShare - ctx.paidDuringWeek - acctInvoiced - heldCash, category: "rev", label: "Sales at the till", bookInPnL: false)
        co = s.companies[i]
        for (job, net) in ctx.retentionHeld.sorted(by: { $0.key < $1.key }) where net > 0 {
            let part = jsRound(net * cashShare + net * invoiced)
            var recv = s.bills.receivables(of: co.id)
            if let k = recv.firstIndex(where: { $0.int("pj") == job && $0.flag("held") }) { recv[k].amount += part }
            else { var r = Receivable(amount: part, dueWeek: s.week + 1000, willDefault: false, business: co.id); r.set("pj", job); r.set("held", true); recv.append(r) }
            s.bills.setReceivables(recv, of: co.id)
        }
        for job in ctx.retentionReleased {
            var recv = s.bills.receivables(of: co.id)
            for k in recv.indices where recv[k].int("pj") == job && recv[k].flag("held") {
                recv[k].raw.removeValue(forKey: "held")
                recv[k].dueWeek = s.week + Self.defectWeeks
            }
            s.bills.setReceivables(recv, of: co.id)
        }
        for inv in acctInvoices where inv.amount > 0 {
            var r = Receivable(amount: inv.amount, dueWeek: inv.due, willDefault: inv.bad, business: co.id)
            r.set("ac", inv.id); r.set("ld", inv.late)
            let who = co.value(CompanyKey.keyAccounts).array.first { $0["id"].int == inv.id }?["name"].string ?? ""
            r.set("iv", InvoiceBook.issue(&s.bills, business: co.id, week: s.week, customer: who.isEmpty ? "Business customer" : who, gross: inv.amount, tax: 0, dueWeek: inv.due,
                                          lines: [InvoiceBook.Line(description: "Goods and services supplied, week \(s.week + 1)", quantity: 1, net: inv.amount)]))
            s.bills.receivables.append(r)
        }
        if invoiced > 0 && rev > 0 {
            let extra = s.random.chance(0.18) ? s.random.int(1, 4) : 0
            let t = bd.paymentTermsWeeks + extra
            let defaultOdds = 0.012 * (s.economy.demand < 0.97 ? 2 : 1)
            var trade = Receivable(amount: max(0, jsRound(gross * invoiced - heldCredit)), dueWeek: s.week + t, willDefault: s.random.chance(defaultOdds), business: co.id)
            if trade.amount > 0 {
                trade.set("iv", InvoiceBook.issue(&s.bills, business: co.id, week: s.week, customer: "Trade customers", gross: trade.amount, tax: 0, dueWeek: trade.dueWeek,
                                                  lines: [InvoiceBook.Line(description: "Sales on account, week \(s.week + 1)", quantity: 1, net: trade.amount)]))
            }
            s.bills.receivables.append(trade)
        }
        if !ctx.cogsIsAccounting { s.bills.add("other", by: co.id, max(0, cogs - jsRound(ctx.goodsCost))) }
        s.companies[i] = co
    }

    static func weekEnd(_ s: inout GameState, _ i: Int, _ bd: Trade, _ ctx: WeekContext, data: GameData, marketing: MarketingTables) {
        let id = s.companies[i].id
        var co = s.companies[i]
        var remaining: [Receivable] = []
        var received = 0.0
        var lostNet = 0.0
        let w0 = World(state: s, data: data)
        var customersPaid: [(account: Int, late: Int, amount: Double)] = []
        for r in s.bills.receivables(of: id) {
            if r.flag("held") { remaining.append(r); continue }
            if r.int("ic") != 0 { remaining.append(r); continue }
            if s.week >= r.dueWeek {
                InvoiceBook.close(&s.bills, number: r.str("iv"), paid: !r.willDefault, week: s.week)
                if r.int("ac") != 0 && !r.willDefault { customersPaid.append((r.int("ac"), r.int("ld"), r.amount)) }
                if !r.willDefault { received += r.amount }
                else {
                    lostNet += r.amount
                }
            } else { remaining.append(r) }
        }
        s.bills.setReceivables(remaining, of: id)
        if lostNet > 0 { var b = co.activity; b.add("loss", lostNet); co.activity = b; s.books.add("loss", lostNet) }
        s.companies[i] = co
        if received != 0 { Payments.companyReceives(&s, companyID: id, amount: received, category: "rev", label: "Customer invoices paid", bookInPnL: false); MarketEvents.notePayment(&s, companyID: id, amount: received, from: "Invoiced customers") }
        CustomerPayments.paid(&s, companyIndex: i, paid: customersPaid, country: w0.country(co))

        CompanyCosts.wages(&s, companyIndex: i, bd, data: data)
        CompanyCosts.rent(&s, companyIndex: i, data: data)
        let w = World(state: s, data: data)
        co = s.companies[i]
        let fixed = OverheadShape.settle(&s, i, bd, base: CompanyCosts.fixedOverhead(co, bd, w), util: ctx.util, w)
        Vat.input(&s, companyIndex: i, net: fixed, data: data)
        adviserFees(&s, i, data: data)
        Cover.weeklyCharge(&s, i, rates: marketing.coverRates, data: data)
        CompanyCosts.leaseInstalments(&s, companyIndex: i, data: data)
        CompanyCosts.premisesValue(&s, companyIndex: i, data: data)
        Marketing.weekly(&s, companyIndex: i, bd, data: data, tables: marketing)
        EquipmentUnits.before(&s, companyIndex: i, bd, data: data)
        CompanyCosts.equipmentWeek(&s, companyIndex: i, utilisation: ctx.util == 0 ? 0.6 : ctx.util, bd, data: data)
        EquipmentUnits.after(&s, companyIndex: i, bd, utilisation: ctx.util == 0 ? 0.6 : ctx.util, data: data)
        PersonalEquipment.weeklyCosts(&s, companyIndex: i, bd, data: data)
        CompanyCosts.groupOverhead(&s, companyIndex: i)

        standing(&s, i, bd, demand: ctx.D, capacity: ctx.cap, utilisation: ctx.util, data: data)
        co = s.companies[i]
        if co.managerID == nil && co.ownerHours >= 20 { co.ownerSkill = clamp(co.ownerSkill + 0.035 * (1 - co.ownerSkill / 120), 0, 100) }
        s.companies[i] = co
        StaffRoutine.weekly(&s, companyIndex: i, bd, data: data, utilisation: ctx.util)
        ManagerModel.weekly(&s, companyIndex: i, bd, data: data, revenue: ctx.rev, utilisation: ctx.util, demand: ctx.D, capacity: ctx.cap, marketing: marketing)
        co = s.companies[i]
        co.set("unitsW", ctx.units)
        s.companies[i] = co
    }
}
