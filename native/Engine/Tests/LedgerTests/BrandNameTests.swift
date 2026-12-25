import XCTest
import GameCore
import Countries
import Simulation

final class BrandNameTests: XCTestCase {
    private static let brands = ["NRK", "SVT", "TVP", "BBC", "ITV", "ARD", "ZDF", "NBC", "ABC", "CBC", "NHK", "KBS", "Globo", "Televisa", "Mediacorp",
                                 "S&P", "FTSE", "DAX", "CAC", "IBEX", "AEX", "TSX", "ASX", "Nikkei", "KOSPI", "Ibovespa", "ISEQ", "Straits Times",
                                 "Super Bowl", "Premier League", "Bundesliga", "La Liga", "Serie A", "Eurovision", "Tour de France", "Sanremo",
                                 "Instagram", "Facebook", "LinkedIn", "Bloomberg", "Nordnett"]

    func testCountryTextNamesNoRealMediaLeagueOrIndexBrand() {
        for country in GameEngine.countriesBySize() {
            let shown: [String] = [country.pack["authorities"]["tv"].string, country.pack["authorities"]["idx"].string,
                                   country.pack["media"]["prime"][0].string, country.pack["media"]["prime"][1].string,
                                   country.pack["media"]["bigAd"].string, country.pack["football"][0].string,
                                   country.pack["flavour"]["stocks"]["TELE"].string]
            for text in shown {
                let words: String = " " + text.replacingOccurrences(of: ",", with: " ").replacingOccurrences(of: ".", with: " ") + " "
                for brand in Self.brands {
                    XCTAssertFalse(words.contains(" \(brand) "), "\(country.code): \(text)")
                }
            }
        }
    }
}
