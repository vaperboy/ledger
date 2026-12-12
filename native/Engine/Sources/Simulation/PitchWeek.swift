import Foundation
import GameCore
import Countries
import Finance
import Businesses
import ComputerPlayers
import Ventures

enum PitchWeek {
    static let computerOpenLimit = 4
    static let computerPitchChance = 0.02
    static let founderOwnShare = 0.2
    static let computerGoals: [Double] = [30_000, 60_000, 120_000, 250_000]
    static let computerWords = ["Foods", "Works", "Labs", "Studio", "Trading", "Kitchen", "Mills", "Goods"]

    static func run(_ state: inout GameState, data: GameData, context: FinanceContext) {
        VentureCompanyHook.closeUnsold(&state)
        let currency = context.homeCurrency(state)
        var pitches = state.pitchWorld
        var ventures = state.ventureWorld
        var market = state.marketWorld
        let before = (pitches, ventures)
        settleDue(&state, pitches: &pitches, ventures: &ventures, market: &market, data: data, context: context, currency: currency)
        computersBack(&state, pitches: &pitches, market: &market, data: data, currency: currency)
        computersPitch(&state, pitches: &pitches, market: &market, data: data, currency: currency)
        guard pitches != before.0 || ventures != before.1 else { return }
        state.pitchWorld = pitches
        state.ventureWorld = ventures
        state.marketWorld = market
    }

    private static func settleDue(_ state: inout GameState, pitches: inout PitchWorld, ventures: inout VentureWorld, market: inout MarketWorld, data: GameData, context: FinanceContext, currency: Currency) {
        for pitch in pitches.pitches where pitch.status == .open {
            let me = state.playerOwner
            if pitch.founder != me && (pitch.goalReached || (pitch.isDue(now: state.week) && pitch.canConvert)) {
                state.convertComputerPitch(pitch.id, currency: currency, pitches: &pitches, ventures: &ventures)
                continue
            }
            guard pitch.isDue(now: state.week) else { continue }
            if pitch.founder == me && pitch.goalReached {
                state.pitchWorld = pitches
                state.ventureWorld = ventures
                state.marketWorld = market
                let converted = state.convertPlayerPitch(pitch.id, data: data, context: context)
                pitches = state.pitchWorld
                ventures = state.ventureWorld
                market = state.marketWorld
                if converted.isDone { continue }
            }
            state.refundPitch(pitch.id, refundWords: "goal not reached", world: &pitches, market: &market)
        }
    }

    private static func computerIDs(_ market: MarketWorld) -> [String] {
        market.computerCash.keys.filter { $0.hasPrefix("cp-") && $0 != MarketFiller.owner.computerID }.sorted()
    }

    private static func computersBack(_ state: inout GameState, pitches: inout PitchWorld, market: inout MarketWorld, data: GameData, currency: Currency) {
        let scale = PitchScale(currency: currency)
        for id in computerIDs(market) {
            let owner = OwnerRef.player(id)
            let cash = market.computerCash[id] ?? 0
            guard let pick = PitchBackerChoice.choose(backer: owner, cash: cash, pitches: pitches.pitches, week: state.week, leastBacking: scale.leastBacking),
                  let pitch = pitches.pitch(pick.pitchID),
                  case .success(let outcome) = PitchRules.back(pitch: pitch, owner: owner, amount: pick.amount, week: state.week, leastBacking: scale.leastBacking) else { continue }
            pitches.replace(outcome.pitch)
            state.applyPitchPayments(outcome.payments, name: pitch.name, world: &pitches, market: &market)
            if pitch.founder == state.playerOwner {
                let who = ComputerLandlords.displayName(owner, countries: data.countries)
                state.note("\(who) backed \(pitch.name) with \(currency.display(pick.amount)).", tone: "good")
            }
        }
    }

    private static func computersPitch(_ state: inout GameState, pitches: inout PitchWorld, market: inout MarketWorld, data: GameData, currency: Currency) {
        let scale = PitchScale(currency: currency)
        let trades = data.catalog.all.filter { SpecialFamilies.isStartable($0) }
        guard !trades.isEmpty else { return }
        for id in computerIDs(market) {
            guard pitches.open.filter({ $0.founder != state.playerOwner }).count < computerOpenLimit else { return }
            let owner = OwnerRef.player(id)
            guard !pitches.open.contains(where: { $0.founder == owner }) else { continue }
            guard PitchBackerChoice.roll(backer: owner, pitch: 0, week: state.week) < computerPitchChance else { continue }
            let style = PitchStyle.allCases[Int(PitchBackerChoice.roll(backer: owner, pitch: 1, week: state.week) * Double(PitchStyle.allCases.count)) % PitchStyle.allCases.count]
            let goal = currency.scaledPrice(computerGoals[Int(PitchBackerChoice.roll(backer: owner, pitch: 2, week: state.week) * Double(computerGoals.count)) % computerGoals.count])
            let weeks = PitchRules.deadlineChoices[Int(PitchBackerChoice.roll(backer: owner, pitch: 3, week: state.week) * Double(PitchRules.deadlineChoices.count)) % PitchRules.deadlineChoices.count]
            let own = VentureCents.rounded(goal * founderOwnShare)
            guard (market.computerCash[id] ?? 0) >= (scale.total(style) + own) * 5 else { continue }
            let trade = trades[Int(PitchBackerChoice.roll(backer: owner, pitch: 4, week: state.week) * Double(trades.count)) % trades.count]
            let word = computerWords[Int(PitchBackerChoice.roll(backer: owner, pitch: 5, week: state.week) * Double(computerWords.count)) % computerWords.count]
            let family = ComputerLandlords.displayName(owner, countries: data.countries).split(separator: " ").last.map(String.init) ?? id
            let pitchID = pitches.takeID()
            guard case .success(let started) = PitchRules.start(id: pitchID, name: "\(family) \(word)", founder: owner, style: style, goal: goal, deadlineWeeks: weeks, week: state.week, tradeID: trade.id, cityID: nil,
                                                                 samplesCost: scale.samples(style), marketingCost: scale.marketing(style), leastGoal: scale.leastGoal) else { pitches.nextID -= 1; continue }
            pitches.pitches.append(started.pitch)
            state.applyPitchPayments(started.payments, name: started.pitch.name, world: &pitches, market: &market)
            if case .success(let backed) = PitchRules.back(pitch: started.pitch, owner: owner, amount: own, week: state.week, leastBacking: scale.leastBacking) {
                pitches.replace(backed.pitch)
                state.applyPitchPayments(backed.payments, name: started.pitch.name, world: &pitches, market: &market)
            }
        }
    }
}
