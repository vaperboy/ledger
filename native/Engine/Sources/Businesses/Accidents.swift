import Foundation
import GameCore
import Countries
import Finance

public enum Accidents {
    static let openingGraceWeeks = 26
    static let injuryRisk: [String: Double] = ["project": 2, "prod": 1.6, "logi": 1.5, "energy": 1.5, "venue": 1.1, "retail": 0.8, "svc": 0.6, "fin": 0.3]
    static let injuryYearlyPerWorker = 0.04
    static let crashYearlyPerVehicle = 0.08

    public static func injuryYearOdds(workers: Int, family: String) -> Double {
        min(0.6, Double(workers) * injuryYearlyPerWorker * (injuryRisk[family] ?? 0.6))
    }

    public static func crashYearOdds(vehicles: Int) -> Double { min(0.7, Double(vehicles) * crashYearlyPerVehicle) }

    public static func weekly(_ s: inout GameState, data: GameData) {
        guard FeatureUnlocks.isUnlocked(.insurance, s) else { return }
        for id in s.companies.filter({ $0.status == .open }).map(\.id) {
            guard let i = s.companyIndex(id), let trade = data.catalog[s.companies[i].type],
                  s.week - (s.companies[i].openedWeek ?? s.companies[i].foundedWeek) >= openingGraceWeeks else { continue }
            var h = HashedRandom("\(s.seed):accident:\(s.week):\(id)")
            let workers = s.staff(of: s.companies[i])
            if !workers.isEmpty, h.next() < injuryYearOdds(workers: workers.count, family: trade.family) / 52 {
                let wage = workers.reduce(0) { $0 + $1.monthlyWage } / Double(workers.count)
                let cost = jsRound(wage * (1 + 5 * h.next()))
                injure(&s, companyID: id, cost: cost, data: data)
            }
            let vehicles = s.vehicles(of: id)
            if !vehicles.isEmpty, h.next() < crashYearOdds(vehicles: vehicles.count) / 52 {
                let hit = vehicles[min(vehicles.count - 1, Int(h.next() * Double(vehicles.count)))]
                let cost = jsRound(hit["cost"].double * (0.08 + 0.35 * h.next()))
                crash(&s, companyID: id, vehicle: hit["name"].string, cost: cost, data: data)
            }
        }
    }

    public static func injure(_ s: inout GameState, companyID: Int, cost: Double, data: GameData) {
        report(&s, companyID: companyID, .injury, cost: cost, title: "Someone was hurt at work", what: "Sick pay, cover and compensation cost", label: "Work injury", data: data)
    }

    public static func crash(_ s: inout GameState, companyID: Int, vehicle: String, cost: Double, data: GameData) {
        report(&s, companyID: companyID, .vehicles, cost: cost, title: vehicle.isEmpty ? "A vehicle was in an accident" : "\(vehicle) was in an accident",
               what: "Repairs cost", label: "Vehicle repair", data: data)
    }

    private static func report(_ s: inout GameState, companyID: Int, _ kind: CoverKind, cost: Double, title: String, what: String, label: String, data: GameData) {
        guard cost > 0, let i = s.companyIndex(companyID) else { return }
        let co = s.companies[i]
        let currency = World(state: s, data: data).currency(co)
        let paid = Cover.claim(&s, companyID: companyID, kind, damage: cost, data: data)
        Payments.companyPays(&s, companyID: companyID, amount: cost, category: "loss", label: label)
        let tail = paid > 0 ? "A claim for \(currency.amount(paid)) is open in Atlas." : "It was not insured."
        s.addMessage(kind: "info", from: co.name, title: "\(title) at \(co.name)", body: "\(what) \(currency.amount(cost)). \(tail)", companyID: co.id, tone: "bad")
    }
}
