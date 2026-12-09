enum StableHash {
    static func fnv1a(_ text: String) -> UInt64 {
        var hash: UInt64 = 0xcbf29ce484222325
        for byte in text.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 0x100000001b3
        }
        return hash
    }

    static func seed(_ parts: [Int], text: String) -> Int {
        var hash = fnv1a(text)
        for part in parts {
            hash ^= UInt64(bitPattern: Int64(part)) &+ 0x9E3779B97F4A7C15 &+ (hash << 6) &+ (hash >> 2)
        }
        return Int(Int32(truncatingIfNeeded: hash ^ (hash >> 32)))
    }
}
