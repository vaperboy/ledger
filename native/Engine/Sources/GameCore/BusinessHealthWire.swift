import Foundation

extension BusinessHealth: Codable {
    static let serverWords: [String: BusinessHealth] = [
        "new": .fresh, "steady": .healthy, "growing": .healthy
    ]

    public init(from decoder: Decoder) throws {
        let word = try decoder.singleValueContainer().decode(String.self)
        if let known = BusinessHealth(rawValue: word) ?? BusinessHealth.serverWords[word] { self = known; return }
        throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Unknown business health \(word)"))
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .fresh: try c.encode("new")
        default: try c.encode(rawValue)
        }
    }
}
