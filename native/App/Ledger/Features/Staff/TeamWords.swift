import SwiftUI
import GameCore
import Countries

enum TeamWords {
    static func plural(_ name: String) -> String {
        let lower = name.lowercased()
        if lower.hasSuffix("person") { return String(name.dropLast(6)) + (name.dropLast(5).last == "p" ? "People" : "people") }
        if ["s", "x", "ch", "sh"].contains(where: { lower.hasSuffix($0) }) { return name + "es" }
        if lower.hasSuffix("y"), let before = lower.dropLast().last, !"aeiou".contains(before) { return String(name.dropLast()) + "ies" }
        return name + "s"
    }

    static func a(_ word: String) -> String {
        let vowel = word.first.map { "aeio".contains($0.lowercased()) } ?? false
        return (vowel ? "an " : "a ") + word
    }

    static func counted(_ count: Int, _ name: String) -> String { "\(count) \(count == 1 ? name.lowercased() : plural(name).lowercased())" }

    static func emptyPlaces(_ count: Int) -> String {
        if count == 0 { return "Nobody is missing" }
        return count == 1 ? "1 place is empty" : "\(count) places are empty"
    }

    static func officeFull(home: Bool) -> String { home ? "The home is full" : "The office is full" }

    static func fullLine(home: Bool, capacity: Int) -> String {
        let room = home ? "place" : "desk"
        if capacity == 1 { return "It has 1 \(room) and it is taken." }
        return "It has \(capacity) \(room)s and \(capacity == 2 ? "both" : "all") are taken."
    }

    static func moveButton(home: Bool) -> String { home ? "Move to a bigger place" : "Move to a bigger office" }

    static func youRunIt(_ hours: Int) -> String { "You run it yourself, \(hours.countText("hour")) of your week." }

    static func managerNote(questions: Int, leaving: Bool) -> String {
        if leaving { return "Is leaving. Find a new one." }
        return questions > 0 ? "Has \(questions.countText("question")) for you" : "Runs it day to day"
    }

    static func cityGap(_ percent: Int) -> String {
        if percent == 0 { return "City average" }
        return "\(Figures.percentPoints(Double(abs(percent)), decimals: 0)) \(percent < 0 ? "below" : "above") average"
    }

    static func raise(first: String, role: String, city: String) -> String {
        "\(first) gets less than other \(plural(role).lowercased())" + (city.isEmpty ? "" : " in \(city)")
    }

    static func deskUsers(_ names: [String]) -> String {
        guard let first = names.first else { return "Nobody uses one yet" }
        if names.count == 1 { return first == "You" ? "You use one" : "\(first) uses one" }
        if names.count == 2 { return "\(first) and \(names[1]) use one each" }
        return "\(first), \(names[1]) and \(names.count - 2) more use one each"
    }

    static func missing(_ roles: [(name: String, count: Int)]) -> String {
        let total = roles.reduce(0) { $0 + $1.count }
        if total <= 0 { return "Nobody is missing" }
        if total >= 3 { return "\(total) people are missing" }
        if roles.count == 1 {
            let name = roles[0].name
            return total == 1 ? "One \(name.lowercased()) is missing" : "Two \(plural(name).lowercased()) are missing"
        }
        let both = "\(a(roles[0].name.lowercased())) and \(a(roles[1].name.lowercased())) are missing"
        return both.prefix(1).uppercased() + both.dropFirst()
    }

    static func finding(_ count: Int, fee: String) -> String {
        let who = count == 1 ? "one" : count == 2 ? "both" : "them"
        return "Finding \(who) costs \(fee), once."
    }
}

struct DashedPlace: View {
    var size: MBPortrait.Size = .m
    var plus = false

    var body: some View {
        Circle()
            .strokeBorder(MB.inkFaint, style: StrokeStyle(lineWidth: 1.5, dash: [4, 4]))
            .frame(width: size.rawValue, height: size.rawValue)
            .overlay { if plus { MBIconView(.plus, size: MB.Icon.m, color: MB.brass) } }
            .accessibilityHidden(true)
    }
}
