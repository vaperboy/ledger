import Countries

public struct RegionTable: Equatable, Sendable {
    public var regionByCountry: [String: String]

    public init(regionByCountry: [String: String]) {
        self.regionByCountry = regionByCountry
    }

    public init(book: CountryBook) {
        self.init(regionByCountry: Dictionary(uniqueKeysWithValues: book.countries.map { ($0.code, $0.region) }))
    }

    public func distance(from origin: String, to destination: String) -> DistanceGroup {
        guard let a = regionByCountry[origin], let b = regionByCountry[destination] else { return .far }
        if a == b { return .near }
        let pair: Set<String> = [a, b]
        if pair == ["Europe", "Middle East"] || pair == ["Americas", "Asia and Pacific"] { return .regional }
        return .far
    }
}
