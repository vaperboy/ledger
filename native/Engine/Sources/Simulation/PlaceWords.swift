import Foundation
import Property

public enum PlaceSentences {
    private static let numbers = ["Nobody", "One", "Two", "Three", "Four", "Five", "Six", "Seven", "Eight", "Nine", "Ten"]

    public static func word(_ count: Int) -> String {
        count >= 0 && count < numbers.count ? numbers[count] : "\(count)"
    }

    public static func overline(kind: String, residents: Int, free: Bool) -> String {
        free && residents == 0 ? "Free \(kind.lowercased())" : kind
    }

    public static func lives(residents: Int, homes: Int, flats: Bool) -> String {
        guard residents > 0 else { return "Nobody lives here." }
        let people = residents == 1 ? "One person lives here" : "\(word(residents)) people live here"
        guard homes > 1 else { return people + "." }
        return people + ", in \(word(homes).lowercased()) \(flats ? "flats" : "homes")."
    }

    public static func city(house: Bool, free: Bool, built: Bool) -> String {
        guard free, built else { return "" }
        return house ? "The city sells it." : "The city rents it out."
    }

    public static func headline(residents: Int, homes: Int, flats: Bool) -> String {
        let people = residents == 1 ? "One person" : "\(word(residents)) people"
        let unit = flats ? "flat" : "home"
        return "\(people), \(word(homes).lowercased()) \(homes == 1 ? unit : unit + "s")"
    }

    public static func relations(regulars: Int) -> String {
        guard regulars > 0 else { return "None of them shop with you yet." }
        return regulars == 1 ? "One of them shops with you." : "\(word(regulars)) of them shop with you."
    }

    public static func first(_ name: String) -> String {
        name.split(separator: " ").first.map(String.init) ?? name
    }

    public static func together(_ names: [String]) -> String {
        if names.count < 2 { return names.first ?? "" }
        return names.dropLast().joined(separator: ", ") + " and " + (names.last ?? "")
    }

    public static func jobs(_ jobs: [String]) -> String {
        let said = together(jobs.filter { !$0.isEmpty }.enumerated().map { $0.offset == 0 ? $0.element : $0.element.lowercased() })
        return said
    }

    public static func about(name: String, age: Int, job: String, street: String) -> String {
        var said = "\(first(name)) is \(age)"
        if !job.isEmpty { said += ", works as: \(job.lowercased())" }
        if !street.isEmpty { said += ", and rents a home on \(street)" }
        return said + "."
    }
}
