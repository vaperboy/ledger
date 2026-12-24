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

enum BlockTint {
    static let tones: [UInt32] = [0xC9D6EC, 0xEBD9AE, 0xCBE5C4, 0xF3C9C0, 0xDCCBF2, 0xF7E98F, 0xB7E4E6, 0xDADADA]
    static let apart: Double = 0.07

    static func distance(_ a: LookRGB, _ b: LookRGB) -> Double {
        let r: Double = a.r - b.r
        let g: Double = a.g - b.g
        let bl: Double = a.b - b.b
        return (r * r + g * g + bl * bl).squareRoot()
    }

    static func assign(_ preferred: [LookRGB]) -> [LookRGB] {
        var out: [LookRGB] = []
        for want in preferred {
            let free: (LookRGB) -> Bool = { (c: LookRGB) -> Bool in out.allSatisfy { distance($0, c) >= apart } }
            if free(want) {
                out.append(want)
            } else if let next = tones.map({ LookRGB($0) }).first(where: free) {
                out.append(next)
            } else {
                out.append(LookRGB(tones[out.count % tones.count]))
            }
        }
        return out
    }
}
