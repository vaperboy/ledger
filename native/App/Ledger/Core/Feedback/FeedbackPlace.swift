import Foundation

enum FeedbackPlace {
    static let limit = 40

    static func label(title: String) -> String {
        let words: [Substring] = title.split(whereSeparator: { (c: Character) -> Bool in c.isWhitespace || c.isNewline })
        return String(words.joined(separator: " ").prefix(limit))
    }

    static func body(place: String, text: String) -> String {
        let tag: String = label(title: place)
        guard !tag.isEmpty else { return String(text.prefix(FeedbackDraft.textLimit)) }
        return String(("[" + tag + "] " + text).prefix(FeedbackDraft.textLimit))
    }
}
