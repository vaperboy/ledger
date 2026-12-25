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
        return "\(people) in \(word(homes).lowercased()) \(homes == 1 ? unit : unit + "s")"
    }

    public static func known(_ count: Int) -> String {
        guard count > 0 else { return "You do not know any of them yet." }
        return count == 1 ? "You know one of them." : "You know \(word(count).lowercased()) of them."
    }

    public static func floors(_ count: Int) -> String {
        count == 1 ? "on one floor" : "on \(word(count).lowercased()) floors"
    }

    public static func job(_ job: String) -> String {
        let said = job.lowercased()
        guard !said.isEmpty, said != "retired", !said.hasPrefix("works") else { return said }
        return ("aeiou".contains(said.first ?? "b") ? "an " : "a ") + said
    }

    public static func first(_ name: String) -> String {
        name.split(separator: " ").first.map(String.init) ?? name
    }

    public static func together(_ names: [String]) -> String {
        if names.count < 2 { return names.first ?? "" }
        return names.dropLast().joined(separator: ", ") + " and " + (names.last ?? "")
    }

    public static func about(name: String, age: Int, job: String) -> String {
        let work = Self.job(job)
        return "\(first(name)) is \(age)" + (work.isEmpty ? "" : " and \(work)") + ". Rents a home here."
    }
}
