import Countries

enum HomeCurrency {
    private static let countries: [Country] = (try? CountryBook.bundled().countries) ?? []

    static func of(_ code: String) -> Currency? {
        countries.first { (c: Country) -> Bool in c.code == code }.map { (c: Country) -> Currency in Currency(country: c, rates: ExchangeRates()) }
    }
}
