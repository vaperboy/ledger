import SwiftUI

struct BlockName: Equatable {
    var text: String
    var size: CGFloat
    var lines: Int

    static func lineCount(_ words: [String], width: CGFloat, measure: (String) -> CGFloat) -> Int {
        var lines: Int = 0
        var line: String = ""
        for word in words {
            let joined: String = line.isEmpty ? word : line + " " + word
            if line.isEmpty {
                line = word
                lines += 1
            } else if measure(joined) <= width {
                line = joined
            } else {
                line = word
                lines += 1
            }
        }
        return lines
    }

    static func fit(_ name: String, width: CGFloat, base: CGFloat, floor: CGFloat, maxLines: Int, measure: @escaping (String, CGFloat) -> CGFloat) -> BlockName {
        let words: [String] = name.split(separator: " ").map { String($0) }
        guard !words.isEmpty else { return BlockName(text: name, size: base, lines: 1) }
        var kept: Int = words.count
        while kept > 0 {
            let part: [String] = Array(words.prefix(kept))
            var size: CGFloat = base
            while size >= floor {
                let wide: (String) -> CGFloat = { (s: String) -> CGFloat in measure(s, size) }
                if part.allSatisfy({ wide($0) <= width }) {
                    let lines: Int = lineCount(part, width: width, measure: wide)
                    if lines <= maxLines { return BlockName(text: part.joined(separator: " "), size: size, lines: lines) }
                }
                size -= 0.5
            }
            kept -= 1
        }
        return BlockName(text: words[0], size: floor, lines: 1)
    }
}
