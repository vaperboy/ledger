import Foundation
import GameCore
import Countries
import Finance
import Businesses

public struct RegistrationPaper: Equatable, Sendable, Identifiable {
    public var id: String
    public var name: String
    public var note: String
    public var fee: Double
}

public struct RegistrationQuote: Equatable, Sendable {
    public var tradeID: String
    public var cityID: String
    public var size: Double
    public var papers: [RegistrationPaper]
    public var laterPapers: [RegistrationPaper]
    public var registrationFee: Double
    public var cash: Double
    public var openingAbout: Double
    public var isFirst: Bool
    public var refusal: String?
    public var applicationFee: Double { papers.reduce(0) { $0 + $1.fee } }
    public var total: Double { applicationFee + registrationFee }
    public var leftAfter: Double { cash - total }
}

public enum RegistrationRefusal: Error, Equatable, Sendable {
    case banned(String), notYetAvailable, notEnoughCash, notAllowedHere

    public var message: String {
        switch self {
        case .banned(let why): return why
        case .notYetAvailable: return "This kind of business is coming in a later update."
        case .notEnoughCash: return "You do not have enough for the papers."
        case .notAllowedHere: return "This company can't be started here."
        }
    }
}

public extension GameEngine {
    func suggestedCompanyNames(tradeID: String, count: Int = 3) -> [String] {
        var out: [String] = []
        for choice in 0..<(count * 4) where out.count < count {
            if let name = CompanySetup.suggestedName(tradeID: tradeID, state: state, data: data, choice: choice), !out.contains(name) { out.append(name) }
        }
        return out
    }

    func canStillChooseSalesChannel(companyID: Int) -> Bool { SalesChannel.refusal(state, companyID: companyID, channel: .consumers) == nil }

    @discardableResult
    mutating func chooseSalesChannel(companyID: Int, channel: SalesChannel) -> String? {
        var why: String?
        update { s, _, _ in why = SalesChannel.choose(&s, companyID: companyID, channel: channel) }
        return why
    }

    var nextCompanyIsFirst: Bool { LifeStories.firstRunPending(state) }

    func registrationSize(tradeID: String, cityID: String) -> Double? {
        guard let bd = data.catalog[tradeID] else { return nil }
        let country = homeCountry
        let city: Country.City = country.city(cityID) ?? country.cities[0]
        let recommended = CompanySetup.recommendedSize(bd, city: city)
        guard nextCompanyIsFirst else { return affordableStartSize(tradeID: tradeID, cityID: city.id) ?? recommended }
        let savings = state.rest[StateKey.startingStory]?["own"].double ?? state.cash
        let room = state.cash + LifeStories.loanCap(savings: savings, data: data) * 0.9
        var probe = state
        probe.cash += Double(Int32.max)
        var size = recommended
        while size > bd.minSize + 0.001 {
            guard let est = CompanySetup.estimate(tradeID: tradeID, cityID: city.id, size: size, state: probe, data: data) else { break }
            if est.documents + est.registration + est.premises + est.requiredEquipment + est.requiredVehicles + est.stock <= room { break }
            size = max(bd.minSize, ((size - 0.1) * 20).rounded() / 20)
        }
        return size
    }

    func registrationRefusal(tradeID: String) -> RegistrationRefusal? {
        guard let bd = data.catalog[tradeID], SpecialFamilies.isStartable(bd) else { return .notYetAvailable }
        if let why = CompanySetup.banReason(tradeID, country: homeCountry) { return .banned(why) }
        if let why = TradeUnlocks.refusal(bd, state) { return .banned(why) }
        if nextCompanyIsFirst && !TradeUnlocks.isStarter(tradeID) { return .banned("Bigger trades open as you level up.") }
        return nil
    }

    func registrationQuote(tradeID: String, cityID: String) -> RegistrationQuote? {
        readMemo.value(stateStamp, "registrationQuote|\(tradeID)|\(cityID)") { registrationQuoteFresh(tradeID: tradeID, cityID: cityID) }
    }

    private func registrationQuoteFresh(tradeID: String, cityID: String) -> RegistrationQuote? {
        guard let bd = data.catalog[tradeID], let size = registrationSize(tradeID: tradeID, cityID: cityID) else { return nil }
        var trial = self
        trial.update { s, _, _ in s.cash += Double(Int32.max) }
        guard case .success(let id) = trial.writeRegistration(tradeID: tradeID, cityID: cityID, size: size, name: "tmp"), let co = trial.state.company(id) else { return nil }
        let w = World(state: trial.state, data: data)
        let later = OpeningChecklist.premisesPapers(co, bd, w)
        func paper(_ doc: String) -> RegistrationPaper? {
            guard let d = Documents.definition(doc, country: w.country(co), tables: data.catalog.tables) else { return nil }
            return RegistrationPaper(id: doc, name: d.name, note: d.note, fee: Documents.cost(doc, company: co, bd, w))
        }
        let now = Documents.needed(co, bd, w).filter { !later.contains($0) }.compactMap(paper)
        let steps = trial.companySetUp(companyID: id)?.steps ?? []
        let about = steps.filter { $0.needed && !$0.done }.reduce(0) { $0 + $1.cost }
        return RegistrationQuote(tradeID: tradeID, cityID: cityID, size: size, papers: now, laterPapers: later.compactMap(paper),
                                 registrationFee: w.country(co).registrationFee, cash: state.cash, openingAbout: about,
                                 isFirst: nextCompanyIsFirst, refusal: registrationRefusal(tradeID: tradeID)?.message)
    }

    mutating func register(tradeID: String, cityID: String, name: String) -> Result<Int, RegistrationRefusal> {
        if let why = registrationRefusal(tradeID: tradeID) { return .failure(why) }
        guard let quote = registrationQuote(tradeID: tradeID, cityID: cityID) else { return .failure(.notAllowedHere) }
        if quote.total > state.cash + 0.5 { return .failure(.notEnoughCash) }
        let first = nextCompanyIsFirst
        var trial = self
        let written = trial.writeRegistration(tradeID: tradeID, cityID: cityID, size: quote.size, name: name)
        guard case .success(let id) = written else { return written }
        trial.update { s, data, _ in
            if first { s.rest[StateKey.startingStory]?["first"] = .number(Double(id)) }
            s.stockGovernmentMachineShopForPlayer(data: data)
            s.note("You registered \(s.company(id)?.name ?? "a company").", tone: "good", companyID: id)
            DayMoves.openCard(&s, data: data)
        }
        trial.settleTutorial()
        self = trial
        return .success(id)
    }

    private mutating func writeRegistration(tradeID: String, cityID: String, size: Double, name: String) -> Result<Int, RegistrationRefusal> {
        var result: Result<Int, RegistrationRefusal> = .failure(.notAllowedHere)
        update { s, data, ctx in
            let made = CompanySetup.create(&s, tradeID: tradeID, cityID: cityID, size: size, name: name.isEmpty ? nil : name, data: data, context: ctx, shareCapital: 0)
            switch made {
            case .failure(.banned(let why)): result = .failure(.banned(why))
            case .failure(.notEnoughCash): result = .failure(.notEnoughCash)
            case .failure: result = .failure(.notAllowedHere)
            case .success(let id):
                guard let i = s.companyIndex(id), let bd = data.catalog[tradeID] else { return }
                var flags = s.companies[i].value(CompanyKey.flags).object
                flags[OpeningChecklist.doorsKey] = .number(1)
                s.companies[i].set(CompanyKey.flags, .object(flags))
                ItemHooks.opening(&s, companyID: id, data: data)
                SalesItems.startBare(&s, companyID: id)
                let w = World(state: s, data: data)
                let later = OpeningChecklist.premisesPapers(s.companies[i], bd, w)
                for doc in Documents.needed(s.companies[i], bd, w) where !later.contains(doc) {
                    if Documents.applySigned(doc, companyID: id, state: &s, data: data) == .notEnoughCash {
                        result = .failure(.notEnoughCash)
                        return
                    }
                }
                result = .success(id)
            }
        }
        return result
    }
}
