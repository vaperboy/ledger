import Foundation
import GameCore
import Countries
import Employees
import Finance
import Businesses

public enum LifeStory: String, CaseIterable, Sendable {
    case loan, heir
    case fresh

    public var title: String { self == .loan ? "Start-up loan" : self == .heir ? "Heir" : "New business" }
    public var tagline: String {
        switch self {
        case .loan: return "The bank lends you a start-up loan. The classic start."
        case .heir: return "The family café is yours: open with a small team. Cash in your account, no loan."
        case .fresh: return "Your chosen business, open on the first day. The bank lends what the kit costs beyond your savings."
        }
    }
    public var needsCity: Bool { self == .heir }
}

public extension GameEngine {

    var lifeStory: LifeStory { LifeStory(rawValue: state.rest[StateKey.startingStory]?["story"].string ?? "") ?? .loan }
}

enum LifeStories {
    static func startingSavings(country: Country, data: GameData, context: FinanceContext, state s: GameState) -> Double {
        let fy = data.balance.firstYear
        let currency = context.currency(country.code, s)
        let floor: Double = country.shareCapitalMinimum + country.registrationFee
        return max(floor, currency.tidy(currency.scaledPrice(fy.startSavings)))
    }

    static func applyFresh(_ s: inout GameState, data: GameData, context: FinanceContext, tradeID: String, name: String) -> Bool {
        guard let country = data.countries[s.homeCountryCode], let city = country.city(s.player.cityID) ?? country.cities.first else { return false }
        let savings: Double = startingSavings(country: country, data: data, context: context, state: s)
        Ledger.move(&s, savings, why: "Starting money")
        guard case .success(let opened) = openFirstCompany(&s, data: data, context: context, tradeID: tradeID, cityID: city.id, name: name, savings: savings) else { return false }
        return s.company(opened.companyID)?.status == .open
    }

    static func applySavings(_ s: inout GameState, data: GameData, context: FinanceContext) -> Bool {
        guard let country = data.countries[s.homeCountryCode] else { return false }
        let savings: Double = startingSavings(country: country, data: data, context: context, state: s)
        Ledger.move(&s, savings, why: "Starting money")
        s.rest[StateKey.startingStory] = .object(["story": .string(LifeStory.fresh.rawValue), "cash": .number(savings), "own": .number(savings), "grant": .number(0),
                                                  "loan": .number(0), "weeks": .number(Double(data.balance.firstYear.startRunwayWeeks)), "pending": .bool(true)])
        return true
    }

    struct FirstRunAssembly {
        var companyID: Int
        var loan: Double
        var premises: CompanySetup.PremisesResult?
        var report: CompanySetup.SetupReport
        var monthly = 0.0
        var grant = 0.0
    }

    static func loanCap(savings: Double, data: GameData) -> Double { savings * data.balance.firstYear.startLoanCapMultiple }

    static func openFirstCompany(_ s: inout GameState, data: GameData, context: FinanceContext, tradeID: String, cityID: String, name: String, savings: Double,
                                 size: Double? = nil, pick: NewCompanyPlan.Pick? = nil, choices: SetupChoices = SetupChoices()) -> Result<FirstRunAssembly, CompanySetup.StartError> {
        guard var assembly = assemble(&s, data: data, context: context, tradeID: tradeID, cityID: cityID, name: name, savings: savings, size: size, pick: pick, choices: choices) else {
            return .failure(.notAllowedHere)
        }
        if pick?.buy == true || pick?.place != nil, assembly.premises != .ok { return .failure(assembly.premises == .notEnoughCash ? .notEnoughCash : .notAllowedHere) }
        guard assembly.loan <= loanCap(savings: savings, data: data) else { return .failure(.notEnoughCash) }
        finance(&s, assembly: &assembly, data: data, context: context, savings: savings)
        return .success(assembly)
    }

    static func assemble(_ s: inout GameState, data: GameData, context: FinanceContext, tradeID: String, cityID: String, name: String, savings: Double,
                         size requested: Double?, pick: NewCompanyPlan.Pick?, choices: SetupChoices) -> FirstRunAssembly? {
        guard TradeUnlocks.isStarter(tradeID), let bd = data.catalog[tradeID], SpecialFamilies.isStartable(bd), let country = data.countries[s.homeCountryCode],
              let city = country.city(cityID) ?? country.cities.first else { return nil }
        let size = requested ?? CompanySetup.recommendedSize(bd, city: city)
        let bridge: Double = 1e9
        Ledger.moveRaw(&s, bridge)
        guard case .success(let id) = CompanySetup.create(&s, tradeID: tradeID, cityID: city.id, size: size, name: name.isEmpty ? nil : name, data: data, context: context) else { return nil }
        let built = CompanyAssembly.assemble(&s, data: data, companyID: id, pick: pick, choices: choices, mode: .firstRun)
        guard s.companyIndex(id) != nil else { return nil }
        openAtOnce(&s, companyID: id, data: data)
        Ledger.moveRaw(&s, -bridge)
        let keep: Double = savings * data.balance.firstYear.startKeepShare
        return FirstRunAssembly(companyID: id, loan: StartGrant.roundUp(max(0, keep - s.cash)), premises: built.premises, report: built.report)
    }

    static func finance(_ s: inout GameState, assembly: inout FirstRunAssembly, data: GameData, context: FinanceContext, savings: Double) {
        guard let i = s.companyIndex(assembly.companyID) else { return }
        let fy = data.balance.firstYear
        let weeks: Double = Double(fy.startRunwayWeeks)
        assembly.monthly = OpeningLoan.open(&s, companyID: assembly.companyID, amount: assembly.loan)
        let overheads: Double = context.weeklyOverheads(s.companies[i], s)
        let weekly: Double = overheads + assembly.monthly * 12 / 52
        assembly.grant = StartGrant.roundUp(min(savings * fy.startGrantCapShare, max(0, weekly * weeks)))
        StartGrant.pay(&s, companyID: assembly.companyID, amount: assembly.grant)
        s.rest[StateKey.startingStory] = .object(["story": .string(LifeStory.fresh.rawValue), "cash": .number(savings + assembly.grant), "own": .number(savings), "grant": .number(assembly.grant),
                                   "loan": .number(assembly.loan), "weeks": .number(weeks)])
    }

    static func firstRunPending(_ s: GameState) -> Bool { (s.rest[StateKey.startingStory]?["pending"].bool ?? false) && firstCompanyID(s) == nil }

    static func firstCompanyID(_ s: GameState) -> Int? {
        guard let story = s.rest[StateKey.startingStory], story["pending"].bool, !story["first"].isNull else { return nil }
        let id = story["first"].int
        return s.company(id)?.status.isLive == true ? id : nil
    }

    static func payStartGrant(_ s: inout GameState, companyID: Int, data: GameData, context: FinanceContext) {
        guard let i = s.companyIndex(companyID) else { return }
        let fy = data.balance.firstYear
        let savings = s.rest[StateKey.startingStory]?["own"].double ?? 0
        let borrowed = s.rest[StateKey.startingStory]?["loan"].double ?? 0
        let monthly = s.loans.filter { $0.name == OpeningLoan.label }.reduce(0.0) { $0 + $1.monthlyPayment }
        let weekly = context.weeklyOverheads(s.companies[i], s) + monthly * 12 / 52
        let grant = StartGrant.roundUp(min(savings * fy.startGrantCapShare, max(0, weekly * Double(fy.startRunwayWeeks))))
        StartGrant.pay(&s, companyID: companyID, amount: grant)
        s.rest[StateKey.startingStory] = .object(["story": .string(LifeStory.fresh.rawValue), "cash": .number(savings + grant), "own": .number(savings), "grant": .number(grant),
                                                  "loan": .number(borrowed), "weeks": .number(Double(fy.startRunwayWeeks))])
    }

    static func openAtOnce(_ s: inout GameState, companyID id: Int, data: GameData) {
        guard let i = s.companyIndex(id), let bd = data.catalog[s.companies[i].type] else { return }
        var docs = s.companies[i].value(CompanyKey.documents)
        for d in Documents.needed(s.companies[i], bd, World(state: s, data: data)) {
            var entry = docs[d]
            entry["st"] = .string("ok")
            for k in ["done", "ok", "w0"] where entry[k].isNull { entry[k] = .number(Double(s.week)) }
            docs[d] = entry
        }
        s.companies[i].set(CompanyKey.documents, docs)
        s.companies[i].raw["ownOut"] = nil
        s.companies[i].ownerHours = 40
        OpeningChecklist.orderStock(&s, companyIndex: i, data: data)
        _ = OpeningChecklist.open(&s, companyIndex: i, data: data)
    }

    static func applyHeir(_ s: inout GameState, data: GameData, context: FinanceContext) -> Bool {
        guard let bd = data.catalog["cafe"], let country = data.countries[s.homeCountryCode],
              let city = country.city(s.player.cityID) ?? country.cities.first else { return false }
        let currency = context.currency(country.code, s)
        let savings = currency.scaledPrice(50000)
        let size = CompanySetup.recommendedSize(bd, city: city)
        var probe = s; probe.cash += Double(Int32.max)
        guard let est = CompanySetup.estimate(tradeID: "cafe", cityID: city.id, size: size, state: probe, data: data) else { return false }
        let put = currency.tidy(est.total * 1.3)
        Ledger.move(&s, put + savings + est.personalOutlay, why: "Inheritance: the family café and cash")
        let last = country.lastNames.isEmpty ? "Family" : s.random.pick(country.lastNames)
        guard case .success(let id) = CompanySetup.create(&s, tradeID: "cafe", cityID: city.id, size: size, name: "\(last) Café", data: data, context: context) else { return false }
        _ = CompanySetup.quickSetupReport(&s, companyID: id, data: data, options: CompanySetup.SetupOptions(optionalEquipment: true))
        guard let i = s.companyIndex(id) else { return false }
        let w = World(state: s, data: data)
        var docs = s.companies[i].value(CompanyKey.documents)
        for d in Documents.needed(s.companies[i], bd, w) {
            docs[d] = .object(["st": "ok", "done": .number(Double(s.week)), "ok": .number(Double(s.week)), "w0": .number(Double(s.week))])
        }
        s.companies[i].set(CompanyKey.documents, docs)
        _ = OpeningChecklist.open(&s, companyIndex: i, data: data)
        s.companies[i].awareness = max(s.companies[i].awareness, 45)
        s.companies[i].reputation = max(s.companies[i].reputation, 60)
        s.companies[i].ownerHours = 25
        s.companies[i].set("inherited", 1)
        let left = s.cash - savings
        if left > 0 { Payments.playerPays(&s, left, label: "Inheritance tax and lawyer") }
        s.rest[StateKey.startingStory] = .object(["story": .string(LifeStory.heir.rawValue)])
        return s.companies[i].status == .open
    }
}

public enum OpeningLoan {
    public static let label = "Opening loan"
    static let months = 60
    static let margin = 0.035

    @discardableResult
    static func open(_ s: inout GameState, companyID: Int, amount: Double) -> Double {
        guard amount > 0, s.companyIndex(companyID) != nil else { return 0 }
        var l = Loan(raw: [:])
        l.id = s.makeID(); l.kind = "cons"; l.name = label
        l.balance = amount; l.originalAmount = amount; l.margin = margin
        l.termMonths = months; l.startWeek = s.week
        l.monthlyPayment = Banking.payment(principal: amount, margin: margin, months: Double(months), state: s)
        s.loans.append(l)
        Payments.companyReceives(&s, companyID: companyID, amount: amount, category: nil, label: label, bookInPnL: false)
        return l.monthlyPayment
    }

    public static func amount(_ s: GameState) -> Double { s.rest[StateKey.startingStory]?["loan"].double ?? 0 }
}

public enum StartGrant {
    public static let label = "Government start-up grant"

    static func roundUp(_ v: Double) -> Double { (v / 100).rounded(.up) * 100 }

    static func pay(_ s: inout GameState, companyID: Int, amount: Double) {
        guard amount > 0, let i = s.companyIndex(companyID) else { return }
        Payments.companyReceives(&s, companyID: companyID, amount: amount, category: nil, label: label, bookInPnL: false)
    }

    public static func amount(_ s: GameState) -> Double { s.rest[StateKey.startingStory]?["grant"].double ?? 0 }
}
