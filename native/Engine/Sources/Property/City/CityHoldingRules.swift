import Foundation
import Countries

public enum CityHoldingRules {
    public static func share(held: Int, open: Int, tuning: CityTuning = .bundled) -> Double {
        Double(held) / Double(max(open, tuning.rules.shareMinimumPlaces, 1))
    }

    public static func priceMultiplierMille(held: Int, open: Int, tuning: CityTuning = .bundled) -> Int {
        let over = max(0, share(held: held, open: open, tuning: tuning) - tuning.rules.hoardFreeShare)
        return Int((exp(over * tuning.rules.hoardSteep) * 1000).rounded())
    }

    public static func demanded(_ amount: Int, mille: Int?) -> Int {
        amount * (mille ?? 1000) / 1000
    }

    public static func askingPrice(_ place: CityPlace, heldAlready: Int, open: Int, tuning: CityTuning = .bundled) -> Int {
        place.basePrice * priceMultiplierMille(held: heldAlready + 1, open: open, tuning: tuning) / 1000
    }

    public static func askingRent(_ place: CityPlace, heldAlready: Int, open: Int, tuning: CityTuning = .bundled) -> Int {
        place.baseRent * priceMultiplierMille(held: heldAlready + 1, open: open, tuning: tuning) / 1000
    }

    public static func hoardingLevy(_ place: CityPlace, heldAlready: Int, open: Int, tuning: CityTuning = .bundled) -> Int {
        askingPrice(place, heldAlready: heldAlready, open: open, tuning: tuning) - place.basePrice
    }

    public static func landTaxPpm(held: Int, open: Int, tuning: CityTuning = .bundled) -> Int {
        tuning.rules.landTaxBasePpm + tuning.rules.landTaxSharePpm * held / max(open, tuning.rules.shareMinimumPlaces, 1)
    }

    public static func emptyPlotPercent(emptyMonths: Int, tuning: CityTuning = .bundled) -> Int {
        min(tuning.rules.emptyPlotCapPercent, 100 + tuning.rules.emptyPlotStepPercent * max(0, emptyMonths))
    }

    public static func monthlyLandTax(value: Int, held: Int, open: Int, emptyMonths: Int = 0, areaTaxPercent: Int = 100, tuning: CityTuning = .bundled) -> Int {
        value * landTaxPpm(held: held, open: open, tuning: tuning) * emptyPlotPercent(emptyMonths: emptyMonths, tuning: tuning) / 1_200_000_000 * areaTaxPercent / 100
    }

    public static func isBusy(taken: Int, open: Int, tuning: CityTuning = .bundled) -> Bool {
        open > 0 && taken * 100 >= tuning.rules.cityBusyPercent * open
    }

    public static func sellBackPrice(value: Int, tuning: CityTuning = .bundled) -> Int {
        value * tuning.rules.sellBackPercent / 100
    }
}

public extension Country {
    var openingOrder: [City] {
        cities.sorted { a, b in
            let first = CityLayout.isCapital(country: code, city: a.id), second = CityLayout.isCapital(country: code, city: b.id)
            return first == second ? (b.population, a.id) < (a.population, b.id) : first
        }
    }
    var startCity: City? { openingOrder.first }
}
