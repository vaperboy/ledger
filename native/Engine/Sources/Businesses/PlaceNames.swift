import Foundation
import GameCore
import Countries

enum PlaceNames {
    private static let styles: JSONValue = {
        guard let url = Bundle.module.url(forResource: "street_styles", withExtension: "json", subdirectory: "Resources"),
              let data = try? Data(contentsOf: url), let json = try? JSONDecoder().decode(JSONValue.self, from: data) else { return .null }
        return json
    }()

    static func styleOf(_ countryCode: String) -> String { styles[countryCode].string }

    private static func pick(_ a: [String], _ r: inout HashedRandom) -> String {
        a.isEmpty ? "" : a[min(a.count - 1, Int(r.next() * Double(a.count)))]
    }

    static func district(_ country: Country, _ r: inout HashedRandom) -> String {
        let starts = country.companyNameStarts.isEmpty ? ["Nova"] : country.companyNameStarts
        let ends = country.pack["names"]["coinEnd"].array.map { $0.string }
        let start = pick(starts, &r)
        return joined(start, pick(ends.isEmpty ? ["ton", "field", "ham", "ford"] : ends, &r))
    }

    static func joined(_ start: String, _ ending: String) -> String {
        let root = shortRoot(start)
        var tail = ending
        if let l = root.last?.lowercased(), let f = tail.first?.lowercased(), l == f { tail.removeFirst() }
        return root + tail
    }

    static func shortRoot(_ start: String) -> String {
        let words = start.split(whereSeparator: { !$0.isLetter }).map(String.init)
        let whole = words.joined()
        guard whole.count > 6 else { return whole }
        if words.count > 1, words[0].count >= 3, words[0].count <= 6 { return words[0] }
        var root = Array(whole.prefix(5))
        func isVowel(_ c: Character) -> Bool {
            "aeiouyæø".contains(String(c).folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil))
        }
        while root.count > 3, isVowel(root[root.count - 1]) { root.removeLast() }
        while root.count > 3, let last = root.last?.lowercased(), "lrwfmn".contains(last),
              !isVowel(root[root.count - 2]), root[root.count - 2].lowercased() != last {
            root.removeLast()
        }
        return String(root)
    }

    static func street(_ style: String, last rawLast: String, number n: Int, _ r: inout HashedRandom) -> String {
        let last = rawLast.isEmpty ? "Nova" : rawLast
        let compact = last.replacingOccurrences(of: " ", with: "").replacingOccurrences(of: "de", with: "", options: .anchored)
        switch style {
        case "german": return compact + pick(["straße", "weg", "allee", "platz"], &r) + " \(n)"
        case "dutch": return compact + pick(["straat", "laan", "weg"], &r) + " \(n)"
        case "norwegian": return compact + pick(["s gate", "veien", "gata"], &r) + " \(n)"
        case "swedish": return compact + pick(["gatan", "vägen"], &r) + " \(n)"
        case "danish": return compact + pick(["s Allé", "vej", "gade"], &r) + " \(n)"
        case "finnish": return compact + pick(["nkatu", "ntie"], &r) + " \(n)"
        case "polish": return "ul. \(last) \(n)"
        case "lithuanian": return "\(last) g. \(n)"
        case "french": return "\(n) " + pick(["Rue", "Avenue", "Boulevard", "Place"], &r) + " \(last)"
        case "spanish": return pick(["Calle", "Avenida", "Paseo"], &r) + " \(last), \(n)"
        case "italian": return pick(["Via", "Corso", "Viale"], &r) + " \(last) \(n)"
        case "portuguese": return pick(["Rua", "Avenida", "Travessa"], &r) + " \(last), \(n)"
        case "japanese":
            let chome: Int = Int(r.next() * 4) + 1
            return "\(last) \(chome)-chome-\(n)"
        case "korean": return "\(last)-ro \(n)"
        case "american": return "\(n) \(last) " + pick(["Street", "Avenue", "Boulevard", "Drive"], &r)
        default: return "\(n) \(last) " + pick(["Street", "Road", "Lane", "Way", "Row"], &r)
        }
    }

    static func title(seed: Int, country: Country, cityID: String, cityName: String, tier: Int, group: String, week: Int, kind: String) -> String {
        var r = HashedRandom("\(seed):pname:\(country.code):\(cityID):\(group):\(week / 26):\(tier)")
        let lasts = country.pack["names"]["last"].array.map { $0.string }
        let n = Int(r.next() * 60) + 2
        let lastName: String = pick(lasts, &r)
        let st = street(styleOf(country.code), last: lastName, number: n, &r)
        let area = district(country, &r)
        let industrial = ["industrial", "workshop", "warehouse", "yard", "factory", "farm", "mill"].contains(kind)
        switch tier {
        case 0:
            let est = pick(industrial ? ["Industrial Estate", "Trading Estate", "Business Park"] : ["Business Park", "Trading Estate", "Retail Park"], &r)
            return "Unit \(Int(r.next() * 18) + 1), \(area) \(est)"
        case 1: return st + ", " + area
        case 2: return st + ", " + area
        case 3: return st + ", " + cityName + " " + pick(["Old Town", "Quarter", "Market"], &r)
        default: return st + ", " + cityName + " centre"
        }
    }

    static func photoSlot(seed: Int, group: String, index: Int) -> Int {
        var r = HashedRandom("\(seed):pslot:\(group)")
        return (Int(r.next() * 3) + index) % 3
    }
}
