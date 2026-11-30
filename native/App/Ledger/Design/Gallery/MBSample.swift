import Foundation
import Countries

enum MBSample {
    static let currency: Currency = Currency(country: (try! CountryBook.bundled()).countries.first { $0.currencyCode == "GBP" }!, rates: ExchangeRates())

    static let chart: [Double] = (0..<30).map { (i: Int) -> Double in
        let t: Double = Double(i) / 29
        return 16_280_000 + 27_103 * (t + 0.06 * sin(3 * Double.pi * t) * (1 - t))
    }

    static let week: [Double?] = [1200, 3283, nil, nil, nil, nil, nil]

    static let faces: [String] = ["c12", "m7"]

    static let look = AvatarLook()

    static let trades: [String] = ["trade.bank", "trade.airline", "trade.bakery"]

    static let logo: MBArtKey = .cell(sheet: "logos", cell: "l001")
}
