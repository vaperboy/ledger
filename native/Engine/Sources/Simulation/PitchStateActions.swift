import Foundation
import GameCore
import Countries
import Finance
import Businesses
import Ventures

extension GameState {
    mutating func startPlayerPitch(name: String, style: PitchStyle, goal: Double, deadlineWeeks: Int, tradeID: String, cityID: String, data: GameData, currency: Currency) -> VentureActionResult {
        let scale = PitchScale(currency: currency)
        guard let trade = data.catalog[tradeID], SpecialFamilies.isStartable(trade) else { return .refused("That kind of business cannot be pitched yet.") }
        guard data.countries.resolve(homeCountryCode, orHome: homeCountryCode).city(cityID) != nil else { return .refused("Pick a city.") }
        let cost = scale.total(style)
        guard Payments.liquid(self) >= cost else { return .refused("Samples and marketing cost \(currency.display(cost)). You do not have that in your account.") }
        var pitches = pitchWorld
        var market = marketWorld
        let id = pitches.takeID()
        let started = PitchRules.start(id: id, name: name, founder: playerOwner, style: style, goal: goal, deadlineWeeks: deadlineWeeks, week: week, tradeID: tradeID, cityID: cityID,
                                       samplesCost: scale.samples(style), marketingCost: scale.marketing(style), leastGoal: scale.leastGoal)
        switch started {
        case .failure(let error):
            return .refused(error.words(currency: currency, leastBacking: scale.leastBacking))
        case .success(let outcome):
            pitches.pitches.append(outcome.pitch)
            applyPitchPayments(outcome.payments, name: outcome.pitch.name, world: &pitches, market: &market)
            pitchWorld = pitches
            marketWorld = market
            return .done("\(outcome.pitch.name) is open for backers. Samples and marketing cost \(currency.display(cost)).")
        }
    }

    mutating func backPlayerPitch(_ id: Int, amount: Double, currency: Currency) -> VentureActionResult {
        let scale = PitchScale(currency: currency)
        var pitches = pitchWorld
        var market = marketWorld
        guard let pitch = pitches.pitch(id) else { return .refused("That pitch is gone.") }
        let money = VentureCents.rounded(amount)
        guard Payments.liquid(self) >= money else { return .refused("You do not have \(currency.display(money)) in your account.") }
        switch PitchRules.back(pitch: pitch, owner: playerOwner, amount: money, week: week, leastBacking: scale.leastBacking) {
        case .failure(let error):
            return .refused(error.words(currency: currency, leastBacking: scale.leastBacking))
        case .success(let outcome):
            pitches.replace(outcome.pitch)
            applyPitchPayments(outcome.payments, name: pitch.name, world: &pitches, market: &market)
            pitchWorld = pitches
            marketWorld = market
            return .done("You backed \(pitch.name) with \(currency.display(money)). It is held until the goal is reached.")
        }
    }

    mutating func cancelPlayerPitch(_ id: Int, currency: Currency) -> VentureActionResult {
        var pitches = pitchWorld
        var market = marketWorld
        guard let pitch = pitches.pitch(id) else { return .refused("That pitch is gone.") }
        guard case .success = PitchRules.cancel(pitch: pitch, by: playerOwner, week: week) else { return .refused("Only the founder can withdraw a pitch.") }
        refundPitch(id, refundWords: "pitch withdrawn", world: &pitches, market: &market)
        pitchWorld = pitches
        marketWorld = market
        return .done("\(pitch.name) is withdrawn. Backers got their money back.")
    }

    mutating func convertPlayerPitch(_ id: Int, data: GameData, context: FinanceContext) -> VentureActionResult {
        let backup = self
        let currency = context.homeCurrency(self)
        var pitches = pitchWorld
        var ventures = ventureWorld
        var market = marketWorld
        guard let pitch = pitches.pitch(id) else { return .refused("That pitch is gone.") }
        guard pitch.status == .open else { return .refused("This pitch has ended.") }
        guard pitch.founder == playerOwner else { return .refused("Only the founder can turn a pitch into a company.") }
        guard pitch.canConvert else { return .refused("Reach \(PitchRules.convertPercent) in 100 of the goal first.") }
        guard let tradeID = pitch.tradeID, let cityID = pitch.cityID, let trade = data.catalog[tradeID], SpecialFamilies.isStartable(trade) else { return .refused("That kind of business cannot be started now.") }
        let ventureID = ventures.takeID()
        switch PitchRules.convert(pitch: pitch, ventureID: ventureID, homeCountry: homeCountryCode, week: week, shareValue: currency.rate) {
        case .failure(let error):
            return .refused(error.words(currency: currency, leastBacking: PitchScale(currency: currency).leastBacking))
        case .success(let conversion):
            pitches.replace(conversion.pitch)
            ventures.ventures.append(conversion.venture)
            guard case .success(let funded) = VentureCompanyFunding.fund(venture: conversion.venture, runner: playerOwner, companyID: 0) else { return .refused("The money could not be released.") }
            applyVentureOutcome(funded, world: &ventures, market: &market)
            guard case .success(let companyID) = CompanySetup.create(&self, tradeID: tradeID, cityID: cityID, size: nil, name: pitch.name, countryCode: nil, data: data, context: context) else {
                self = backup
                return .refused("The company could not be registered. Check your account and try again.")
            }
            if let index = pitches.pitches.firstIndex(where: { $0.id == id }) { pitches.pitches[index].companyID = companyID }
            if var venture = ventures.venture(ventureID) {
                venture.company?.companyID = companyID
                ventures.replace(venture)
            }
            pitchWorld = pitches
            ventureWorld = ventures
            marketWorld = market
            note("\(pitch.name) is now your company. Choose premises, workers and a manager to open it.", tone: "good", companyID: companyID)
            return .done("\(pitch.name) is a company now. Choose its premises, workers and manager.")
        }
    }
}

extension PitchError {
    func words(currency: Currency, leastBacking: Double) -> String {
        switch self {
        case .emptyName: return "Give the pitch a name."
        case .goalTooSmall(let least): return "The goal must be at least \(currency.display(least))."
        case .deadlineNotAllowed: return "Pick one of the deadlines."
        case .notOpen: return "This pitch has ended."
        case .pastDeadline: return "The deadline has passed."
        case .backingTooSmall: return "The smallest backing is \(currency.display(leastBacking))."
        case .overGoal(let room): return room > 0 ? "Only \(currency.display(room)) is still needed." : "The goal is already reached."
        case .belowConvertLine: return "Reach \(PitchRules.convertPercent) in 100 of the goal first."
        case .tooManyShares: return "A backing is too small to get a share."
        case .notFounder: return "Only the founder can do that."
        }
    }
}
