import Foundation

public enum NameFilter {
    public static let reserved: [String] = ["admin", "moderator", "ledger", "support", "staff", "official"]
    public static let blockedWords: Set<String> = Set(("shit shits shitty shithead shite cunt cunts nazi nazis bitch bitches whore whores rape raped rapes rapist rapists nigg niggs niggas nigger niggers fagg fags fag slut sluts wanker wankers twat retard retards pussy porn fitte fitta kuk hore horer horunge javla jaevla rasshol neger knulla luder fisse perker scheisse fotze wichser schlampe missgeburt kanker hoer kut klootzak putain merde salope connard encule pute nique mierda puta puto putas pendejo cabron joder verga maricon caralho porra buceta cazzo stronzo puttana vaffanculo merda kurwa chuj pizda jebac pierdole").split(separator: " ").map { (w: Substring) -> String in String(w) })
    public static let blockedStems: [String] = ["fuck", "nigga", "faggot", "bullshit", "dipshit", "asshole", "arschloch", "hurensohn", "filhodaputa"]

    private static let digits: [Character: Character] = ["0": "o", "1": "i", "3": "e", "4": "a", "5": "s", "7": "t", "8": "b", "@": "a", "$": "s"]
    private static let letters: [Character: String] = ["ß": "ss", "æ": "ae", "œ": "oe", "ø": "o", "ł": "l"]
    private static let plain: Set<Character> = Set("abcdefghijklmnopqrstuvwxyz")

    public static func squashed(_ raw: String) -> String {
        String(raw.lowercased().compactMap { (c: Character) -> Character? in
            if let swapped = digits[c] { return swapped }
            if !c.isLetter && !c.isNumber { return nil }
            return c
        })
    }

    public static func tokens(_ raw: String) -> [String] {
        var spaced = ""
        var previous: Character = " "
        for c in raw {
            if previous.isLowercase && c.isUppercase { spaced.append(" ") }
            spaced.append(c)
            previous = c
        }
        let folded: String = spaced.lowercased().folding(options: .diacriticInsensitive, locale: Locale(identifier: "en_US_POSIX"))
        var flat = ""
        for c in folded {
            if let long = letters[c] { flat += long } else { flat.append(digits[c] ?? c) }
        }
        return flat.split(whereSeparator: { (c: Character) -> Bool in !plain.contains(c) }).map { (s: Substring) -> String in String(s) }
    }

    private static func candidates(_ raw: String) -> [String] {
        let parts: [String] = tokens(raw)
        var found: [String] = parts
        found.append(parts.joined())
        var run = ""
        for part in parts + [""] {
            if part.count == 1 {
                run += part
            } else {
                if run.count > 1 { found.append(run) }
                run = ""
            }
        }
        return found
    }

    public static func isBlocked(_ raw: String) -> Bool {
        candidates(raw).contains { (word: String) -> Bool in
            blockedWords.contains(word) || blockedStems.contains { (stem: String) -> Bool in word.contains(stem) }
        }
    }

    public static func isReserved(_ raw: String) -> Bool {
        let flat = squashed(raw)
        return reserved.contains { flat.contains($0) }
    }

    public static func isWebAddress(_ raw: String) -> Bool {
        let flat = squashed(raw)
        return flat.contains("http") || flat.contains("www")
    }
}
