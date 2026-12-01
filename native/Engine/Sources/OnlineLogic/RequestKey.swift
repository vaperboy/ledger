import Foundation

public enum RequestKey {
    public static func make() -> String {
        "r-" + UUID().uuidString.lowercased()
    }
}

public struct Idempotent<Value: Sendable>: Sendable {
    public let key: String
    public let value: Value

    public init(key: String, value: Value) {
        self.key = key
        self.value = value
    }
}
