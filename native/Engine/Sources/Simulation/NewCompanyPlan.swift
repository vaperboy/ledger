import Foundation
import GameCore
import Countries
import Finance
import Businesses

public struct SetupChoices: Hashable, Sendable {
    public enum Stock: String, CaseIterable, Hashable, Sendable {
        case full, half, none
        public var share: Double { self == .full ? 1 : self == .half ? 0.5 : 0 }
        public var title: String { self == .full ? "Full opening stock" : self == .half ? "Half the opening stock" : "No opening stock" }
    }
    public var stock: Stock = .full
    public var optionalEquipment = false
    public var team: CompanySetup.SetupOptions.Team = .minimum
    public var putInto: Double? = nil
    public var channel: SalesChannel? = nil
    public var colour = ""
    public var sign = ""
    public var backdrop = ""
    public init(stock: Stock = .full, optionalEquipment: Bool = false, team: CompanySetup.SetupOptions.Team = .minimum, putInto: Double? = nil,
                channel: SalesChannel? = nil) {
        self.stock = stock; self.optionalEquipment = optionalEquipment; self.team = team; self.putInto = putInto;
        self.channel = channel
    }
}

public struct PlanLine: Equatable, Sendable, Identifiable {
    public enum Kind: String, Equatable, Sendable { case mandatory, optional, deposit, fee, workingCapital }
    public var id: String
    public var title: String
    public var amount: Double
    public var kind: Kind
    public var note: String
}

public struct PlanAlternative: Equatable, Sendable, Identifiable {
    public var id: String
    public var title: String
    public var detail: String
    public var needed: Double
    public var saving: Double
    public var price: Double = 0
    public var size: Double? = nil
    public var monthlyRent: Double? = nil
}

public struct NewCompanyPlan: Equatable {
    public enum PremisesKind: Equatable, Sendable {
        case place
        case home
        case none
    }

    public struct PremisesOption: Equatable, Sendable, Identifiable {
        public var id: Int { index }
        public var index: Int
        public var name: String
        public var landlord: String
        public var squareMetres: Double
        public var location: Double
        public var monthlyRent: Double
        public var rentUpfront: Double
        public var deposit: Double
        public var fitOut: Double
        public var purchasePrice: Double
        public var buyUpfront: Double
        public var downPayment: Double
        public var canBuy: Bool
        public var sellerDeposit: Double
        public var unavailable: String? = nil
    }

    public struct Pick: Hashable, Sendable {
        public var listingIndex: Int
        public var buy: Bool
        public var financing: ContractFinancing?
        public var place: FoundingPlace? = nil
        public init(listingIndex: Int, buy: Bool, financing: ContractFinancing? = nil) {
            self.listingIndex = listingIndex; self.buy = buy; self.financing = financing
        }
    }

    public var tradeID: String
    public var estimate: CompanySetup.Estimate
    public var premisesKind: PremisesKind
    public var options: [PremisesOption]
    public var standardIndex: Int
    public var pick: Pick?
    public var total: Double
    public var premisesCost: Double
    public var registrationAndCapital: Double
    public var intoCompany: Double
    public var available: Double
    public var personalLeft: Double
    public var shortfall: Double
    public var registrationShortfall: Double
    public var risks: [String]
    public var isFunded: Bool { shortfall <= 0 && registrationShortfall <= 0 }
    public var feesNow: Double { estimate.registration + estimate.abroad }
    public var ownMoneyIn: Double { intoCompany + estimate.shareCapital }
    public var payNow: Double { firstRun?.paidFromSavings ?? (ownMoneyIn + feesNow) }
    public var isShortOfMoney: Bool { available < total + registrationAndCapital }
    public var choices = SetupChoices()
    public var lines: [PlanLine] = []
    public var neededNow = 0.0
    public var recommendedInvestment = 0.0
    public var mandatoryTotal = 0.0, optionalTotal = 0.0, workingCapital = 0.0
    public var notChosen: [PlanLine] = []
    public var personalReserve = 0.0
    public var accountsAfter: Double { max(0, available - registrationAndCapital - intoCompany) }
    public var companyCashAfterSetup: Double { intoCompany - mandatoryTotal + registrationAndCapitalInCompany - optionalTotal }
    public var registrationAndCapitalInCompany = 0.0
    public var alternatives: [PlanAlternative] = []
    public var firstRun: FirstRunQuote?
    public var keepsReserve: Bool { accountsAfter + 0.5 >= personalReserve }
    public var keptBack: Double { lines.filter { $0.kind == .workingCapital }.reduce(0) { $0 + $1.amount } }
    public func usable(keepingReserve: Bool) -> Double { max(0, available - (keepingReserve ? personalReserve : 0)) }
    public func openingShort(price: Double, keepingReserve: Bool) -> Double { firstRun == nil ? max(0, price - usable(keepingReserve: keepingReserve)) : 0 }
}

public struct SignedPaper: Equatable, Sendable, Identifiable {
    public var id: String
    public var name: String
    public var note: String
}

public struct NewCompanyOutcome: Equatable {
    public var companyID: Int
    public var premises: CompanySetup.PremisesResult?
    public var setupNotes: [String]
    public var skipped: [CompanySetup.SetupSkipped] = []
    public var companyCash = 0.0
    public var accountsAfter = 0.0
}

public extension GameEngine {
    func suggestedCompanyName(tradeID: String) -> String? {
        CompanySetup.suggestedName(tradeID: tradeID, state: state, data: data)
    }

    func signedPapers(tradeID: String, cityID: String, size: Double) -> [SignedPaper] {
        guard let bd = data.catalog[tradeID], let (tmp, id) = previewCompany(tradeID: tradeID, cityID: cityID, size: size), let co = tmp.company(id) else { return [] }
        let w = World(state: tmp, data: data)
        return Documents.needed(co, bd, w).compactMap { (doc: String) -> SignedPaper? in
            guard Documents.cost(doc, company: co, bd, w) <= 0, let d = Documents.definition(doc, country: w.country(co), tables: data.catalog.tables) else { return nil }
            return SignedPaper(id: doc, name: d.name, note: d.note)
        }
    }

    func previewCompany(tradeID: String, cityID: String, size: Double, countryCode: String? = nil) -> (state: GameState, companyID: Int)? {
        var tmp = state
        tmp.cash += Double(Int32.max)
        let cx = FinanceContext(countries: data.countries, trades: data.catalog)
        guard case .success(let id) = CompanySetup.create(&tmp, tradeID: tradeID, cityID: cityID, size: size, name: "tmp", countryCode: countryCode, data: data, context: cx) else { return nil }
        return (tmp, id)
    }

    func newCompanyPlan(tradeID: String, cityID: String, size: Double, pick: NewCompanyPlan.Pick? = nil, countryCode: String? = nil,
                        choices: SetupChoices = SetupChoices(), withAlternatives: Bool = true) -> NewCompanyPlan? {
        guard let bd = data.catalog[tradeID] else { return nil }
        var probe = state
        probe.cash += Double(Int32.max)
        guard let est = CompanySetup.estimate(tradeID: tradeID, cityID: cityID, size: size, countryCode: countryCode, state: probe, data: data) else { return nil }
        let kind: NewCompanyPlan.PremisesKind = {
            guard let k = bd.premisesKind, k != "none" else { return .none }
            return k == "home" ? .home : .place
        }()
        var options: [NewCompanyPlan.PremisesOption] = []
        if kind == .place, let (tmp, id) = previewCompany(tradeID: tradeID, cityID: cityID, size: size, countryCode: countryCode), let co = tmp.company(id) {
            let w = World(state: tmp, data: data)
            for l in CompanySetup.listings(for: co, bd, w) {
                guard let t = CompanySetup.premisesTerms(co, l, data: data, world: w) else { continue }
                let sellerDeposit = PaymentContract.deposit(contractPrice: PaymentContract.contractPrice(cashPrice: t.purchasePrice))
                let record = w.state.holdings.record(l.building)
                let taken = record.map { $0.usedBy != nil || $0.owner == w.state.playerOwner } == true || w.state.lease(on: l.building) != nil
                options.append(.init(index: l.index, name: l.name, landlord: l.landlord, squareMetres: l.squareMetres, location: l.location,
                                     monthlyRent: t.monthlyRent, rentUpfront: t.deposit + t.fitOut, deposit: t.deposit, fitOut: t.fitOut,
                                     purchasePrice: t.purchasePrice, buyUpfront: t.downPayment + t.fitOut, downPayment: t.downPayment,
                                     canBuy: bd.premisesKind != "slope", sellerDeposit: sellerDeposit,
                                     unavailable: taken ? "Already taken. Choose another place." : nil))
            }
        }
        let standard = min(2, max(0, options.count - 1))
        if kind == .place, let spot = pick?.place, let option = mapOption(spot, tradeID: tradeID, cityID: cityID, size: size, countryCode: countryCode) { options.insert(option, at: 0) }
        var chosen = pick
        if let p = chosen, !options.contains(where: { $0.index == p.listingIndex }) { chosen = nil }
        if let p = chosen, p.buy, options.first(where: { $0.index == p.listingIndex })?.canBuy == false { chosen = nil }
        for i in options.indices {
            let open = sellerContractOpen(cashPrice: options[i].purchasePrice)
            let asked = chosen?.listingIndex == options[i].index ? chosen?.financing : nil
            let financing = asked ?? (open ? .sellerContract : .bankMortgage)
            options[i].buyUpfront = (financing == .sellerContract ? options[i].sellerDeposit : options[i].downPayment) + options[i].fitOut
        }
        if chosen?.buy == true, chosen?.financing == nil, let o = options.first(where: { $0.index == chosen?.listingIndex }) {
            chosen?.financing = sellerContractOpen(cashPrice: o.purchasePrice) ? .sellerContract : .bankMortgage
        }
        var premisesCost = est.premises
        if kind == .place, let o = options.first(where: { $0.index == (chosen?.listingIndex ?? standard) }) {
            premisesCost = (chosen?.buy ?? false) ? o.buyUpfront : o.rentUpfront
        }
        let total = est.total - est.premises + premisesCost
        let outlay = est.personalOutlay
        let financed: Bool = LifeStories.firstRunPending(state)
        let reserve = personalReserve()
        let available = financed ? max(Payments.liquid(state), total + outlay + reserve) : Payments.liquid(state)
        let regShort = financed ? 0 : max(0, est.registration + est.shareCapital + est.abroad - state.cash)
        let optionalEquip = max(0, est.equipment - est.requiredEquipment) + max(0, est.vehicles - est.requiredVehicles)
        let stockChosen = jsRound(est.stock * choices.stock.share)
        let payroll = choices.team == .minimum ? est.minimumPayroll : est.firstPayroll
        let chosenOption = options.first(where: { $0.index == (chosen?.listingIndex ?? standard) })
        var lines: [PlanLine] = []
        var notChosen: [PlanLine] = []
        func add(_ id: String, _ title: String, _ amount: Double, _ kind: PlanLine.Kind, _ note: String = "") {
            if amount > 0 { lines.append(PlanLine(id: id, title: title, amount: amount, kind: kind, note: note)) }
        }
        add("docs", "Permits and documents", est.documents, .mandatory, "Needed before it can open.")
        add("reqEq", "Equipment the trade cannot open without", est.requiredEquipmentUpfront, .mandatory, "A fifth down where it can be financed.")
        add("reqVeh", "Required vehicles (down payment)", est.requiredVehicles, .mandatory, "The rest is a loan the company repays monthly.")
        if kind == .place, let o = chosenOption {
            let buying = chosen?.buy ?? false
            add("deposit", buying ? "Deposit on the place" : "Rent deposit (returned when you leave)", buying ? o.buyUpfront - o.fitOut : o.deposit, .deposit, "")
            add("fitout", "Fit-out of the place", o.fitOut, .mandatory, "")
        } else { add("prem", "Premises", premisesCost, .mandatory, "") }
        add("property", "First property (deposit and costs)", est.property, .mandatory, "")
        add("wait", "Wages and rent while a long licence is awaited", est.wait, .mandatory, "")
        add("reg", "Registration", est.registration, .fee, "")
        add("abroad", "Representative and counsel abroad", est.abroad, .fee, "")
        add("optEq", "Optional equipment and vehicles", choices.optionalEquipment ? optionalEquip : 0, .optional, "Chosen by you.")
        add("stock", choices.stock.title, stockChosen, .optional, "Bought when the last paper is approved, only in the share you chose.")
        add("payroll", choices.team == .minimum ? "First month of the core team" : "First month of the whole standard team", payroll, .workingCapital, "Keep this in your account to pay wages.")
        add("buffer", "Working buffer", est.buffer, .workingCapital, "Keep this in your account for the first weeks.")
        if !choices.optionalEquipment && optionalEquip > 0 {
            notChosen.append(PlanLine(id: "optEq", title: "Optional equipment and vehicles", amount: optionalEquip, kind: .optional, note: "Not bought. Add it when the business can carry it."))
        }
        if choices.stock != .full, est.stock > 0 {
            notChosen.append(PlanLine(id: "stockRest", title: "The rest of the standard opening stock", amount: est.stock - stockChosen, kind: .optional, note: "Not bought now."))
        }
        if choices.team == .minimum, est.firstPayroll - est.minimumPayroll > 0 {
            notChosen.append(PlanLine(id: "team", title: "The rest of the standard team (a month)", amount: est.firstPayroll - est.minimumPayroll, kind: .optional, note: "Not hired now; each hire is a monthly cost."))
        }
        let mandatory = lines.filter { $0.kind == .mandatory || $0.kind == .deposit }.reduce(0) { $0 + $1.amount }
        let optionalSum = lines.filter { $0.kind == .optional }.reduce(0) { $0 + $1.amount }
        let working = lines.filter { $0.kind == .workingCapital }.reduce(0) { $0 + $1.amount }
        let fees = lines.filter { $0.kind == .fee }.reduce(0) { $0 + $1.amount }
        let recommendedIDs: Set<String> = ["payroll", "buffer"]
        let needed = lines.filter { $0.kind != .fee && !recommendedIDs.contains($0.id) }.reduce(0) { $0 + $1.amount }
        let wanted = needed
        let into: Double
        if let put = choices.putInto { into = max(0, min(put, available - outlay)) } else { into = max(0, min(wanted, available - reserve - outlay)) }
        let shortfall = max(0, needed + outlay - available)
        let cur = homeCurrency
        var risks: [String] = []
        if available < total + outlay {
            risks.append("You have \(cur.amount(available)), less than the \(cur.amount(total + outlay)) this business should start with. Only the papers and the place are paid now. Buy the rest as money comes in.")
        }
        if est.wait > 0 {
            risks.append("You have to wait for a licence. The price already has the pay and rent for that time (\(cur.amount(est.wait))), and no money comes in until you get it.")
        }
        if kind == .home { risks.append("It starts at home, so there is no rent. With four or more people, they work worse each week until you move to a place of its own.") }
        if chosen?.buy ?? false {
            let owed = chosen?.financing == .sellerContract ? "pay the seller every day for a year, or pay off a 15-year mortgage if you pick the bank when you sign" : "pay off a 15-year mortgage"
            risks.append("Buying costs a deposit now, and then you \(owed). If you sell later, you get what the place is worth then.")
        }
        risks.append("It earns nothing until it is open. Most new businesses need a few months before they make money.")
        var plan = NewCompanyPlan(tradeID: tradeID, estimate: est, premisesKind: kind, options: options, standardIndex: standard, pick: chosen, total: total,
                                  premisesCost: premisesCost, registrationAndCapital: outlay, intoCompany: into, available: available,
                                  personalLeft: max(0, available - outlay - into), shortfall: shortfall,
                                  registrationShortfall: regShort, risks: risks)
        plan.choices = choices
        plan.lines = lines
        plan.notChosen = notChosen
        plan.neededNow = needed
        plan.recommendedInvestment = mandatory + optionalSum + working
        plan.mandatoryTotal = mandatory + fees
        plan.optionalTotal = optionalSum
        plan.workingCapital = working
        plan.personalReserve = reserve
        if financed { plan.firstRun = firstRunQuote(tradeID: tradeID, cityID: cityID, size: size, pick: chosen, choices: choices) }
        plan.registrationAndCapitalInCompany = est.shareCapital
        if pick == nil, kind == .place, plan.shortfall > 0, let cheap = options.min(by: { $0.rentUpfront < $1.rentUpfront }), cheap.index != standard,
           cheap.rentUpfront < (chosenOption?.rentUpfront ?? .infinity),
           var cheaper = newCompanyPlan(tradeID: tradeID, cityID: cityID, size: size, pick: .init(listingIndex: cheap.index, buy: false), countryCode: countryCode, choices: choices, withAlternatives: false),
           cheaper.shortfall < plan.shortfall {
            cheaper.pick = nil; cheaper.standardIndex = cheap.index
            plan = cheaper
        }
        if withAlternatives && (shortfall > 0 || !plan.keepsReserve || plan.openingShort(price: plan.price, keepingReserve: choices.putInto == nil) > 0) {
            plan.alternatives = setupAlternatives(plan, size: size, cityID: cityID, countryCode: countryCode, pick: pick)
        }
        return plan
    }

    func suggestedChoices(tradeID: String, cityID: String, size: Double, pick: NewCompanyPlan.Pick? = nil) -> SetupChoices {
        var c = SetupChoices()
        for stock in [SetupChoices.Stock.full, .half, .none] {
            c.stock = stock
            if let p = newCompanyPlan(tradeID: tradeID, cityID: cityID, size: size, pick: pick, choices: c, withAlternatives: false), p.isFunded { return c }
        }
        return c
    }

    func personalReserve() -> Double {
        let instalments = state.loans.reduce(0.0) { $0 + $1.monthlyPayment }
        return jsRound(instalments * 3 + homeCurrency.scaledPrice(2500))
    }

    private func setupAlternatives(_ plan: NewCompanyPlan, size: Double, cityID: String, countryCode: String?, pick: NewCompanyPlan.Pick?) -> [PlanAlternative] {
        guard let bd = data.catalog[plan.tradeID] else { return [] }
        let cur = homeCurrency
        var out: [PlanAlternative] = []
        func offer(_ id: String, _ title: String, _ detail: String, _ p: NewCompanyPlan?, size: Double? = nil) {
            guard let p, p.neededNow < plan.neededNow - 1 else { return }
            let rent: Double? = id == "rent" ? p.options.first { $0.index == (p.pick?.listingIndex ?? p.standardIndex) }?.monthlyRent : nil
            out.append(PlanAlternative(id: id, title: title, detail: detail + " Needs \(cur.amount(p.neededNow)) instead of \(cur.amount(plan.neededNow)).",
                                       needed: p.neededNow, saving: plan.neededNow - p.neededNow, price: p.price, size: size, monthlyRent: rent))
        }
        if plan.choices.optionalEquipment || plan.choices.stock != .none || plan.choices.team == .standard {
            var c = plan.choices
            c.optionalEquipment = false; c.team = .minimum; c.stock = plan.choices.stock == .full ? .half : .none; c.putInto = nil
            offer("lean", "Core team, only what it must have", "Only the required equipment, the core team and less opening stock.",
                  newCompanyPlan(tradeID: plan.tradeID, cityID: cityID, size: size, pick: pick, countryCode: countryCode, choices: c, withAlternatives: false))
        }
        if pick?.buy == true {
            var rented = NewCompanyPlan.Pick(listingIndex: pick?.listingIndex ?? plan.standardIndex, buy: false)
            rented.place = pick?.place
            offer("rent", "Rent the place instead of buying", "Only a deposit and the fit-out go out now.",
                  newCompanyPlan(tradeID: plan.tradeID, cityID: cityID, size: size, pick: rented, countryCode: countryCode, choices: plan.choices, withAlternatives: false))
        }
        let smaller = max(bd.minSize, ((size - 0.5) * 2).rounded() / 2)
        if smaller < size {
            offer("smaller", "Start smaller (size \(NumberStyle.home.number(smaller, decimals: 1)))", "Fewer people, less equipment and a smaller place.",
                  newCompanyPlan(tradeID: plan.tradeID, cityID: cityID, size: smaller, pick: nil, countryCode: countryCode, choices: plan.choices, withAlternatives: false),
                  size: smaller)
        }
        return out
    }

    func tutorialLimited(_ c: SetupChoices) -> SetupChoices {
        var out = c
        out.team = .minimum
        out.optionalEquipment = false
        return out
    }

    mutating func foundFirstCompany(tradeID: String, cityID: String, size: Double?, name: String?, pick: NewCompanyPlan.Pick?, choices: SetupChoices) -> Result<NewCompanyOutcome, CompanySetup.StartError> {
        if let channel = choices.channel, !SalesChannel.canChoose(channel, tradeID: tradeID) { return .failure(.notAllowedHere) }
        let savings: Double = state.rest[StateKey.startingStory]?["own"].double ?? state.cash
        var next: GameState = state
        let opened = LifeStories.openFirstCompany(&next, data: data, context: context, tradeID: tradeID, cityID: cityID, name: name ?? "", savings: savings,
                                                  size: size, pick: pick, choices: choices)
        guard case .success(let assembly) = opened else {
            if case .failure(let e) = opened { return .failure(e) }
            return .failure(.notAllowedHere)
        }
        guard next.company(assembly.companyID)?.status == .open else { return .failure(.notAllowedHere) }
        SalesItems.startBare(&next, companyID: assembly.companyID)
        update { s, _, _ in s = next }
        settleTutorial()
        return .success(NewCompanyOutcome(companyID: assembly.companyID, premises: assembly.premises, setupNotes: assembly.report.log, skipped: assembly.report.skipped,
                                          companyCash: state.cash, accountsAfter: state.cash))
    }

    mutating func startCompanyChoosingPremises(tradeID: String, cityID: String, size: Double?, name: String?, pick: NewCompanyPlan.Pick?,
                                               choices requested: SetupChoices = SetupChoices()) -> Result<NewCompanyOutcome, CompanySetup.StartError> {
        guard pick?.buy == true || pick?.place != nil else {
            return foundCompany(tradeID: tradeID, cityID: cityID, size: size, name: name, pick: pick, choices: requested)
        }
        var trial = self
        let result = trial.foundCompany(tradeID: tradeID, cityID: cityID, size: size, name: name, pick: pick, choices: requested)
        guard case .success(let out) = result else { return result }
        guard out.premises == .ok else { return .failure(out.premises == .notEnoughCash ? .notEnoughCash : .notAllowedHere) }
        self = trial
        return result
    }

    internal mutating func foundCompany(tradeID: String, cityID: String, size: Double?, name: String?, pick: NewCompanyPlan.Pick?,
                                        choices requested: SetupChoices) -> Result<NewCompanyOutcome, CompanySetup.StartError> {
        if LifeStories.firstRunPending(state) {
            return foundFirstCompany(tradeID: tradeID, cityID: cityID, size: size, name: name, pick: pick, choices: requested)
        }
        let choices: SetupChoices = tutorialLimited(requested)
        let opensAtOnce: Bool = tutorialFounding
        if let channel = choices.channel, !SalesChannel.canChoose(channel, tradeID: tradeID) { return .failure(.notAllowedHere) }
        let r = startCompany(tradeID: tradeID, cityID: cityID, size: size, name: name, quickSetup: false)
        guard case .success(let id) = r else {
            if case .failure(let e) = r { return .failure(e) }
            return .failure(.notAllowedHere)
        }
        var out = NewCompanyOutcome(companyID: id, premises: nil, setupNotes: [])
        update { s, d, _ in
            let built = CompanyAssembly.assemble(&s, data: d, companyID: id, pick: pick, choices: choices, mode: .home(opensAtOnce: opensAtOnce))
            SalesItems.startBare(&s, companyID: id)
            out.premises = built.premises
            out.setupNotes = built.report.log
            out.skipped = built.report.skipped
            out.companyCash = s.company(id) == nil ? 0 : s.cash
            out.accountsAfter = s.cash
        }
        if opensAtOnce { update { s, d, _ in LifeStories.openAtOnce(&s, companyID: id, data: d) } }
        settleTutorial()
        return .success(out)
    }
}
