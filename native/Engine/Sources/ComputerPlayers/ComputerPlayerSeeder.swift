import Countries
import GameCore

public enum ComputerPlayerSeeder {
    public static let playersPerCountry = 2
    public static let competitorsPerCountry = 12

    public static func profiles(countryCodes: [String], seed: Int) -> [ComputerPlayerProfile] {
        countryCodes.flatMap { code in
            (0..<playersPerCountry).map { slot in profile(countryCode: code, slot: slot, seed: seed) }
        }
    }

    public static func competitorProfiles(countryCode: String, seed: Int) -> [ComputerPlayerProfile] {
        (0..<competitorsPerCountry).map { slot in profile(countryCode: countryCode, slot: slot, seed: seed) }
    }

    public static func profiles(book: CountryBook, seed: Int) -> [ComputerPlayerProfile] {
        profiles(countryCodes: book.countries.map(\.code), seed: seed)
    }

    static func profile(countryCode: String, slot: Int, seed: Int) -> ComputerPlayerProfile {
        var random = DeterministicRandom(seed: StableHash.seed([seed, slot], text: countryCode))
        let boldness = slot == 0 ? random.range(0, 0.5) : slot == 1 ? random.range(0.5, 1) : random.range(0, 1)
        return ComputerPlayerProfile(
            id: "cp-\(countryCode)-\(slot + 1)",
            homeCountryCode: countryCode,
            roles: roles(forSlot: slot),
            temperament: Temperament(boldness: boldness)
        )
    }

    static func roles(forSlot slot: Int) -> [ComputerPlayerRole] {
        if slot >= playersPerCountry { return [.businessOperator] }
        return slot == 0
            ? [.goodsSeller, .producer, .equipmentDealer, .landlord, .businessOperator]
            : [.goodsSeller, .equipmentDealer, .landlord, .businessOperator]
    }
}
