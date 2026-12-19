import Foundation

extension BusinessHealth: Codable {
    static let serverWords: [String: BusinessHealth] = [
        "new": .fresh, "steady": .healthy, "growing": .healthy, "thriving": .thriving, "struggling": .struggling
    ]

    public init(from decoder: Decoder) throws {
        let word = try decoder.singleValueContainer().decode(String.self)
        if let known = BusinessHealth(rawValue: word) ?? BusinessHealth.serverWords[word] { self = known; return }
        throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Unknown business health \(word)"))
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .fresh, .setup: try c.encode("new")
        case .healthy, .tight: try c.encode("steady")
        case .struggling: try c.encode("struggling")
        case .thriving: try c.encode("thriving")
        }
    }
}
