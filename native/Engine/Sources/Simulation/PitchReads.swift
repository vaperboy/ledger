import Foundation
import GameCore
import Countries
import Finance
import Businesses
import Ventures

public struct PitchRow: Identifiable, Equatable, Sendable {
    public enum Phase: String, Sendable { case open, converted, refunded }

    public var id: Int
    public var name: String
    public var founderName: String
    public var tradeName: String
    public var styleName: String
    public var raised: Double
    public var goal: Double
    public var progress: Double
    public var weeksLeft: Int
    public var phase: Phase
    public var isYours: Bool
    public var mineBacked: Double
    public var canConvert: Bool
}

public struct PitchBackerLine: Identifiable, Equatable, Sendable {
    public var id: String
    public var name: String
    public var amount: Double
    public var percent: Double
    public var isYou: Bool
}

public struct PitchPage: Equatable, Sendable {
    public var id: Int
    public var name: String
    public var founderName: String
    public var tradeName: String
    public var cityName: String
    public var styleName: String
    public var styleLooks: String
    public var phase: PitchRow.Phase
    public var raised: Double
    public var goal: Double
    public var progress: Double
    public var room: Double
    public var weeksLeft: Int
    public var convertLineMoney: Double
    public var canConvert: Bool
    public var youAreFounder: Bool
    public var youCanBack: Bool
    public var leastBacking: Double
    public var mineBacked: Double
    public var samplesPaid: Double
    public var marketingPaid: Double
    public var backers: [PitchBackerLine]
    public var ventureID: Int?
    public var companyID: Int?
    public var cash: Double
}

public struct PitchStyleOption: Identifiable, Equatable, Sendable {
    public var id: String
    public var name: String
    public var summary: String
    public var looks: String
    public var samplesCost: Double
    public var marketingCost: Double
    public var totalCost: Double
}

public struct PitchTradeOption: Identifiable, Equatable, Sendable {
    public var id: String
    public var name: String
    public var sector: String
    public var startUpCost: Double
}

public struct PitchCityOption: Identifiable, Equatable, Sendable {
    public var id: String
    public var name: String
}

public struct PitchBuilder: Equatable, Sendable {
    public var styles: [PitchStyleOption]
    public var deadlines: [Int]
    public var trades: [PitchTradeOption]
    public var cities: [PitchCityOption]
    public var cityID: String
    public var leastGoal: Double
    public var cash: Double
}

public extension GameEngine {
    var pitchRows: [PitchRow] {
        let me = state.playerOwner
        let world = state.pitchWorld
        let shown = world.pitches.filter { $0.status == .open || $0.founder == me || $0.backed(by: me) > 0 }
        return shown.map { pitchRow($0) }
            .sorted { $0.phase != $1.phase ? $0.phase == .open : ($0.isYours != $1.isYours ? $0.isYours : $0.id > $1.id) }
    }

    func pitchPage(_ id: Int) -> PitchPage? {
        guard let pitch = state.pitchWorld.pitch(id) else { return nil }
        let me = state.playerOwner
        let scale = PitchScale(currency: homeCurrency)
        let raised = max(pitch.raised, 0.01)
        let backers = pitch.backers.map { PitchBackerLine(id: "\($0.owner)", name: ventureOwnerName($0.owner), amount: $0.amount, percent: $0.amount / raised * 100, isYou: $0.owner == me) }
        let city = pitch.cityID.flatMap { homeCountry.city($0)?.name } ?? ""
        return PitchPage(id: id, name: pitch.name, founderName: ventureOwnerName(pitch.founder), tradeName: pitch.tradeID.flatMap { data.catalog[$0]?.name } ?? "", cityName: city,
                         styleName: pitch.style.name, styleLooks: pitch.style.looks, phase: phase(pitch), raised: pitch.raised, goal: pitch.goal, progress: pitch.progress, room: pitch.room,
                         weeksLeft: pitch.weeksLeft(now: state.week), convertLineMoney: VentureCents.amount(VentureCents.cents(pitch.goal) * PitchRules.convertPercent / 100),
                         canConvert: pitch.canConvert && pitch.founder == me, youAreFounder: pitch.founder == me, youCanBack: pitch.status == .open && pitch.room > 0 && state.week < pitch.deadlineWeek,
                         leastBacking: min(scale.leastBacking, max(pitch.room, 0.01)), mineBacked: pitch.backed(by: me), samplesPaid: pitch.samplesPaid, marketingPaid: pitch.marketingPaid,
                         backers: backers, ventureID: pitch.ventureID, companyID: pitch.companyID, cash: state.cash)
    }

    func pitchBuilder(cityID: String?) -> PitchBuilder {
        let scale = PitchScale(currency: homeCurrency)
        let city = homeCountry.city(cityID ?? state.player.cityID)?.id ?? homeCountry.cities.first?.id ?? ""
        let trades = tradePickerRows(cityID: city).compactMap { row -> PitchTradeOption? in
            guard row.blocked == nil, let cost = row.startUpCost else { return nil }
            return PitchTradeOption(id: row.tradeID, name: row.name, sector: row.sector, startUpCost: cost)
        }.sorted { $0.name < $1.name }
        let styles = PitchStyle.allCases.map {
            PitchStyleOption(id: $0.rawValue, name: $0.name, summary: $0.summary, looks: $0.looks, samplesCost: scale.samples($0), marketingCost: scale.marketing($0), totalCost: scale.total($0))
        }
        return PitchBuilder(styles: styles, deadlines: PitchRules.deadlineChoices, trades: trades, cities: homeCountry.cities.map { PitchCityOption(id: $0.id, name: $0.name) },
                            cityID: city, leastGoal: scale.leastGoal, cash: state.cash)
    }

    private func phase(_ pitch: Pitch) -> PitchRow.Phase {
        switch pitch.status {
        case .open: return .open
        case .converted: return .converted
        case .refunded: return .refunded
        }
    }

    private func pitchRow(_ pitch: Pitch) -> PitchRow {
        let me = state.playerOwner
        return PitchRow(id: pitch.id, name: pitch.name, founderName: ventureOwnerName(pitch.founder), tradeName: pitch.tradeID.flatMap { data.catalog[$0]?.name } ?? "",
                        styleName: pitch.style.name, raised: pitch.raised, goal: pitch.goal, progress: pitch.progress, weeksLeft: pitch.weeksLeft(now: state.week), phase: phase(pitch),
                        isYours: pitch.founder == me, mineBacked: pitch.backed(by: me), canConvert: pitch.canConvert && pitch.founder == me)
    }

    @discardableResult
    mutating func startPitch(name: String, style: PitchStyle, goal: Double, deadlineWeeks: Int, tradeID: String, cityID: String) -> VentureActionResult {
        pitchAction { s, d, c in s.startPlayerPitch(name: name, style: style, goal: goal, deadlineWeeks: deadlineWeeks, tradeID: tradeID, cityID: cityID, data: d, currency: c.homeCurrency(s)) }
    }

    @discardableResult
    mutating func backPitch(pitchID: Int, amount: Double) -> VentureActionResult {
        pitchAction { s, _, c in s.backPlayerPitch(pitchID, amount: amount, currency: c.homeCurrency(s)) }
    }

    @discardableResult
    mutating func withdrawPitch(pitchID: Int) -> VentureActionResult {
        pitchAction { s, _, c in s.cancelPlayerPitch(pitchID, currency: c.homeCurrency(s)) }
    }

    @discardableResult
    mutating func convertPitch(pitchID: Int) -> VentureActionResult {
        pitchAction { s, d, c in s.convertPlayerPitch(pitchID, data: d, context: c) }
    }

    private mutating func pitchAction(_ body: (inout GameState, GameData, FinanceContext) -> VentureActionResult) -> VentureActionResult {
        var result = VentureActionResult.refused("")
        update { s, d, c in result = body(&s, d, c) }
        return result
    }
}
