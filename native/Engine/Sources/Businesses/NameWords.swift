import Foundation
import GameCore

public enum NameWords {
    private static let file: JSONValue = {
        guard let url = Bundle.module.url(forResource: "name_words", withExtension: "json", subdirectory: "Resources"),
              let data = try? Data(contentsOf: url), let json = try? JSONDecoder().decode(JSONValue.self, from: data) else { return .null }
        return json
    }()

    private static let consultingTrades: Set<String> = Set(file["consultingTrades"].array.map { $0.string })
    private static let consultingWords: Set<String> = Set(file["consultingWords"].array.map { $0.string })
    private static let tradeFamilies: Set<String> = ["venue", "retail", "prod", "project"]

    public static func isConsulting(_ name: String) -> Bool {
        name.lowercased().split(separator: " ").contains { consultingWords.contains(String($0)) }
    }

    static func allowsConsulting(family: String, trade: String) -> Bool {
        if trade.isEmpty { return !tradeFamilies.contains(family) }
        return consultingTrades.contains(trade) || family == "fin"
    }

    public static let buildingWords: Set<String> = ["Bau", "Bouw", "Bud", "Builders", "Building", "Byg", "Bygg", "Construcciones", "Construction", "Constructora", "Construções", "Contracting", "Costruzioni", "Engineering", "Entreprenør", "Kensetsu", "Rakennus", "Statyba"]

    static func endings(_ all: [String], country: String, family: String, trade: String) -> (list: [String], wordFirst: Bool) {
        let own: [String] = family == "project" ? all : all.filter { !buildingWords.contains($0) }
        if allowsConsulting(family: family, trade: trade) { return (own, false) }
        let language: String = file["languages"][country].string
        let words: JSONValue = file["words"][language]
        let word: String = words[trade].isNull ? words["@" + family].string : words[trade].string
        if !word.isEmpty { return ([word], file["wordFirst"].array.contains { $0.string == language }) }
        return (own.filter { !isConsulting($0) }, false)
    }
}
