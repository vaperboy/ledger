import Foundation
import Countries
import GameCore
import Production
import Simulation
import Businesses

struct MakingBar: Equatable, Identifiable {
    enum Tone: Equatable { case fine, full, part }
    var id: String
    var title: String
    var value: String
    var fraction: Double
    var tone: Tone
}

struct MakingFacts: Equatable {
    var demand: Bool
    var slowest: ProductionStep.Kind?
    var working: Int
    var workers: Int
    var inputStock: Double
    var freeSpace: Double
    var output: String
    var input: String
    var machine: String
}

enum MakingWords {
    static func season(_ s: ProductionSeason) -> String { s.rawValue }

    static func headline(_ f: MakingFacts, limit: ProductionLimit) -> String {
        if f.demand { return "Demand holds this line back" }
        switch f.slowest {
        case .inputs?: return f.inputStock <= 0 ? "Waiting for \(f.input.lowercased())" : "\(f.input) holds everything back"
        case .workers?: return f.workers == 0 ? "Nobody works on this line" : "Workers hold everything back"
        case .machines?: return f.working == 0 ? "No working \(f.machine.lowercased())" : "The \(f.machine.lowercased()) holds everything back"
        case .storage?: return f.freeSpace <= 0 ? "Storage is full" : "Storage holds everything back"
        case nil: return limit.title
        }
    }

    static func resting(_ output: String, _ s: ProductionSeason) -> String { "\(output) rests this \(season(s))" }

    static func inputLasts(stock: Double, weeks: Double?, unit: String) -> String {
        if stock <= 0 { return "None in stock" }
        guard let weeks else { return "\(stock.buildQuantity) \(unit) in stock" }
        if weeks < 1 { return "Less than a week left" }
        return "Enough for " + BuildText.weeks(Int(saturating: weeks.rounded(.down)))
    }

    static func bar(kind: ProductionStep.Kind, batches: Int?, have: Double, need: Double, flowBatches: Int, slowest: Bool,
                    input: String, inputUnit: String, inputWeeks: Double?, machine: String, output: String) -> MakingBar {
        let used: Double = batches.map { (b: Int) -> Double in b > 0 ? min(1, Double(flowBatches) / Double(b)) : 1 } ?? 1
        let title: String
        let value: String
        var fraction: Double = used
        switch kind {
        case .inputs:
            title = input
            value = inputLasts(stock: have, weeks: inputWeeks, unit: inputUnit)
        case .workers:
            title = "Workers"
            value = "\(Int(saturating: have)) of \(Int(saturating: need))"
        case .machines:
            title = machine
            value = slowest && have > 0 ? "Full, \(output)" : "\(Int(saturating: have)) working"
        case .storage:
            title = "Storage"
            let share: Double = need > 0 ? min(1, max(0, 1 - have / need)) : 0
            value = Figures.percent(share, decimals: 0) + " full"
            fraction = share
        }
        return MakingBar(id: kind.rawValue, title: title, value: value, fraction: slowest ? 1 : fraction,
                         tone: slowest ? .full : (kind == .inputs ? .fine : .part))
    }

    static func fieldValue(seasonYield: Double, perWeek: Double, unit: String, limit: ProductionLimit) -> String {
        if seasonYield <= 0 { return "Resting" }
        if limit.isStuck { return limit.title }
        return "\(perWeek.buildQuantity) \(unit) a week"
    }

    static func fieldNote(season s: ProductionSeason, yield: Double, best: ProductionSeason, bestYield: Double) -> String {
        if yield >= bestYield { return "Best season now" }
        return "Gives most in \(season(best))"
    }

    static func fieldTitle(name: String?, crop: String) -> String {
        guard let name else { return crop }
        return "\(name), \(crop.lowercased())"
    }

    static func harvest(days: Int) -> String { days == 1 ? "Harvest tomorrow" : "Harvest in \(days) days" }

    static func resting(weeksLeft: Int) -> String { "Resting, \(BuildText.weeks(weeksLeft)) left" }

    static func soil(_ quality: Double) -> String {
        if quality > 1.001 { return "rested soil" }
        return quality < 0.999 ? "tired soil" : "good soil"
    }

    static func weather(kind: String) -> String { WeatherEvents.kindWords[kind] ?? kind.capitalized }

    static func fieldLine(days: Int, weather kind: String, soil quality: Double) -> String {
        "\(harvest(days: days)). \(weather(kind: kind)), \(soil(quality))."
    }

    static func due(weeks: Int) -> String { weeks <= 0 ? "Due now" : "Due in " + BuildText.weeks(weeks) }
}
