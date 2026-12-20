import Foundation

enum JSONValueCodingFailure: Error {
    case mismatch
    case missingKey
    case notFinite
}

extension JSONValue {
    var finiteOrNull: JSONValue {
        if case .number(let n) = self, !n.isFinite { return .null }
        return self
    }

    var needsCleaning: Bool {
        switch self {
        case .number(let n): return !n.isFinite || (n == 0 && n.sign == .minus)
        case .array(let a): return a.contains { $0.needsCleaning }
        case .object(let o): return o.values.contains { $0.needsCleaning }
        default: return false
        }
    }

    var cleaned: JSONValue {
        switch self {
        case .number(let n): return !n.isFinite ? .null : n == 0 ? .number(0) : self
        case .array(let a): return .array(a.map { $0.cleaned })
        case .object(let o): return .object(o.mapValues { $0.cleaned })
        default: return self
        }
    }

    func exactInteger<T: FixedWidthInteger>(_ type: T.Type) throws -> T {
        guard case .number(let n) = self, n.isFinite, let r = T(exactly: n) else { throw JSONValueCodingFailure.mismatch }
        return r
    }
}

private func throughText<T: Decodable>(_ type: T.Type, _ value: JSONValue) throws -> T {
    try JSONDecoder().decode(T.self, from: JSONEncoder().encode(value))
}

private func needsTextRoute<T>(_ type: T.Type) -> Bool {
    type == Data.self || type == URL.self || type == Decimal.self
}

private func decodeValue<T: Decodable>(_ type: T.Type, _ value: JSONValue) throws -> T {
    if type == JSONValue.self, let same = (value.needsCleaning ? value.cleaned : value) as? T { return same }
    if needsTextRoute(type) { return try throughText(type, value) }
    return try T(from: ValueDecoder(value: value))
}

private struct ValueDecoder: Decoder {
    let value: JSONValue
    var codingPath: [CodingKey] { [] }
    var userInfo: [CodingUserInfoKey: Any] { [:] }

    func container<Key: CodingKey>(keyedBy type: Key.Type) throws -> KeyedDecodingContainer<Key> {
        guard case .object(let o) = value else { throw JSONValueCodingFailure.mismatch }
        return KeyedDecodingContainer(KeyedValueContainer<Key>(object: o))
    }

    func unkeyedContainer() throws -> UnkeyedDecodingContainer {
        guard case .array(let a) = value else { throw JSONValueCodingFailure.mismatch }
        return UnkeyedValueContainer(items: a)
    }

    func singleValueContainer() throws -> SingleValueDecodingContainer { SingleValueContainer(value: value) }
}

private struct SingleValueContainer: SingleValueDecodingContainer {
    let value: JSONValue
    var codingPath: [CodingKey] { [] }

    func decodeNil() -> Bool { value.finiteOrNull.isNull }
    func decode(_ type: Bool.Type) throws -> Bool { guard case .bool(let b) = value else { throw JSONValueCodingFailure.mismatch }; return b }
    func decode(_ type: String.Type) throws -> String { guard case .string(let s) = value else { throw JSONValueCodingFailure.mismatch }; return s }
    func decode(_ type: Double.Type) throws -> Double { guard case .number(let n) = value, n.isFinite else { throw JSONValueCodingFailure.mismatch }; return n == 0 ? 0 : n }
    func decode(_ type: Float.Type) throws -> Float { try floatValue(value) }
    func decode(_ type: Int.Type) throws -> Int { try value.exactInteger(Int.self) }
    func decode(_ type: Int8.Type) throws -> Int8 { try value.exactInteger(Int8.self) }
    func decode(_ type: Int16.Type) throws -> Int16 { try value.exactInteger(Int16.self) }
    func decode(_ type: Int32.Type) throws -> Int32 { try value.exactInteger(Int32.self) }
    func decode(_ type: Int64.Type) throws -> Int64 { try value.exactInteger(Int64.self) }
    func decode(_ type: UInt.Type) throws -> UInt { try value.exactInteger(UInt.self) }
    func decode(_ type: UInt8.Type) throws -> UInt8 { try value.exactInteger(UInt8.self) }
    func decode(_ type: UInt16.Type) throws -> UInt16 { try value.exactInteger(UInt16.self) }
    func decode(_ type: UInt32.Type) throws -> UInt32 { try value.exactInteger(UInt32.self) }
    func decode(_ type: UInt64.Type) throws -> UInt64 { try value.exactInteger(UInt64.self) }
    func decode<T: Decodable>(_ type: T.Type) throws -> T { try decodeValue(type, value) }
}

private func floatValue(_ value: JSONValue) throws -> Float {
    guard case .number(let n) = value, n.isFinite, let f = Float(n.description), f.isFinite else { throw JSONValueCodingFailure.mismatch }
    return f == 0 ? 0 : f
}

private struct KeyedValueContainer<Key: CodingKey>: KeyedDecodingContainerProtocol {
    let object: [String: JSONValue]
    var codingPath: [CodingKey] { [] }
    var allKeys: [Key] { object.keys.compactMap { Key(stringValue: $0) } }

    func contains(_ key: Key) -> Bool { object[key.stringValue] != nil }

    private func value(_ key: Key) throws -> JSONValue {
        guard let v = object[key.stringValue] else { throw JSONValueCodingFailure.missingKey }
        return v
    }

    func decodeNil(forKey key: Key) throws -> Bool { try value(key).finiteOrNull.isNull }
    func decode(_ type: Bool.Type, forKey key: Key) throws -> Bool { try SingleValueContainer(value: value(key)).decode(type) }
    func decode(_ type: String.Type, forKey key: Key) throws -> String { try SingleValueContainer(value: value(key)).decode(type) }
    func decode(_ type: Double.Type, forKey key: Key) throws -> Double { try SingleValueContainer(value: value(key)).decode(type) }
    func decode(_ type: Float.Type, forKey key: Key) throws -> Float { try SingleValueContainer(value: value(key)).decode(type) }
    func decode(_ type: Int.Type, forKey key: Key) throws -> Int { try SingleValueContainer(value: value(key)).decode(type) }
    func decode(_ type: Int8.Type, forKey key: Key) throws -> Int8 { try SingleValueContainer(value: value(key)).decode(type) }
    func decode(_ type: Int16.Type, forKey key: Key) throws -> Int16 { try SingleValueContainer(value: value(key)).decode(type) }
    func decode(_ type: Int32.Type, forKey key: Key) throws -> Int32 { try SingleValueContainer(value: value(key)).decode(type) }
    func decode(_ type: Int64.Type, forKey key: Key) throws -> Int64 { try SingleValueContainer(value: value(key)).decode(type) }
    func decode(_ type: UInt.Type, forKey key: Key) throws -> UInt { try SingleValueContainer(value: value(key)).decode(type) }
    func decode(_ type: UInt8.Type, forKey key: Key) throws -> UInt8 { try SingleValueContainer(value: value(key)).decode(type) }
    func decode(_ type: UInt16.Type, forKey key: Key) throws -> UInt16 { try SingleValueContainer(value: value(key)).decode(type) }
    func decode(_ type: UInt32.Type, forKey key: Key) throws -> UInt32 { try SingleValueContainer(value: value(key)).decode(type) }
    func decode(_ type: UInt64.Type, forKey key: Key) throws -> UInt64 { try SingleValueContainer(value: value(key)).decode(type) }
    func decode<T: Decodable>(_ type: T.Type, forKey key: Key) throws -> T { try decodeValue(type, value(key)) }

    func nestedContainer<NestedKey: CodingKey>(keyedBy type: NestedKey.Type, forKey key: Key) throws -> KeyedDecodingContainer<NestedKey> {
        try ValueDecoder(value: value(key)).container(keyedBy: type)
    }

    func nestedUnkeyedContainer(forKey key: Key) throws -> UnkeyedDecodingContainer { try ValueDecoder(value: value(key)).unkeyedContainer() }
    func superDecoder() throws -> Decoder { ValueDecoder(value: object["super"] ?? .null) }
    func superDecoder(forKey key: Key) throws -> Decoder { ValueDecoder(value: try value(key)) }
}

private struct UnkeyedValueContainer: UnkeyedDecodingContainer {
    let items: [JSONValue]
    var currentIndex = 0
    var codingPath: [CodingKey] { [] }
    var count: Int? { items.count }
    var isAtEnd: Bool { currentIndex >= items.count }

    private func next() throws -> JSONValue {
        guard currentIndex < items.count else { throw JSONValueCodingFailure.mismatch }
        return items[currentIndex]
    }

    mutating func decodeNil() throws -> Bool {
        if try next().finiteOrNull.isNull { currentIndex += 1; return true }
        return false
    }

    private mutating func take<T>(_ read: (SingleValueContainer) throws -> T) throws -> T {
        let result = try read(SingleValueContainer(value: next()))
        currentIndex += 1
        return result
    }

    mutating func decode(_ type: Bool.Type) throws -> Bool { try take { try $0.decode(type) } }
    mutating func decode(_ type: String.Type) throws -> String { try take { try $0.decode(type) } }
    mutating func decode(_ type: Double.Type) throws -> Double { try take { try $0.decode(type) } }
    mutating func decode(_ type: Float.Type) throws -> Float { try take { try $0.decode(type) } }
    mutating func decode(_ type: Int.Type) throws -> Int { try take { try $0.decode(type) } }
    mutating func decode(_ type: Int8.Type) throws -> Int8 { try take { try $0.decode(type) } }
    mutating func decode(_ type: Int16.Type) throws -> Int16 { try take { try $0.decode(type) } }
    mutating func decode(_ type: Int32.Type) throws -> Int32 { try take { try $0.decode(type) } }
    mutating func decode(_ type: Int64.Type) throws -> Int64 { try take { try $0.decode(type) } }
    mutating func decode(_ type: UInt.Type) throws -> UInt { try take { try $0.decode(type) } }
    mutating func decode(_ type: UInt8.Type) throws -> UInt8 { try take { try $0.decode(type) } }
    mutating func decode(_ type: UInt16.Type) throws -> UInt16 { try take { try $0.decode(type) } }
    mutating func decode(_ type: UInt32.Type) throws -> UInt32 { try take { try $0.decode(type) } }
    mutating func decode(_ type: UInt64.Type) throws -> UInt64 { try take { try $0.decode(type) } }
    mutating func decode<T: Decodable>(_ type: T.Type) throws -> T { try take { try $0.decode(type) } }

    mutating func nestedContainer<NestedKey: CodingKey>(keyedBy type: NestedKey.Type) throws -> KeyedDecodingContainer<NestedKey> {
        let c = try ValueDecoder(value: next()).container(keyedBy: type)
        currentIndex += 1
        return c
    }

    mutating func nestedUnkeyedContainer() throws -> UnkeyedDecodingContainer {
        let c = try ValueDecoder(value: next()).unkeyedContainer()
        currentIndex += 1
        return c
    }

    mutating func superDecoder() throws -> Decoder {
        let d = ValueDecoder(value: try next())
        currentIndex += 1
        return d
    }
}

private enum Part {
    case value(JSONValue)
    case builder(Builder)

    var resolved: JSONValue {
        switch self {
        case .value(let v): return v
        case .builder(let b): return b.resolved
        }
    }
}

private final class Builder {
    var leaf: JSONValue?
    var members: [String: Part]?
    var items: [Part]?

    var resolved: JSONValue {
        if let members {
            var o = [String: JSONValue](minimumCapacity: members.count)
            for (key, part) in members { o[key] = part.resolved }
            return .object(o)
        }
        if let items {
            var a: [JSONValue] = []
            a.reserveCapacity(items.count)
            for part in items { a.append(part.resolved) }
            return .array(a)
        }
        return leaf ?? .object([:])
    }
}

private func encodePart<T: Encodable>(_ value: T) throws -> Part {
    if needsTextRoute(T.self) {
        return .value(try JSONDecoder().decode(JSONValue.self, from: JSONEncoder().encode(value)))
    }
    let child = Builder()
    try value.encode(to: ValueEncoder(builder: child))
    if let leaf = child.leaf, child.members == nil, child.items == nil { return .value(leaf) }
    return .builder(child)
}

private struct ValueEncoder: Encoder {
    let builder: Builder
    var codingPath: [CodingKey] { [] }
    var userInfo: [CodingUserInfoKey: Any] { [:] }

    func container<Key: CodingKey>(keyedBy type: Key.Type) -> KeyedEncodingContainer<Key> {
        if builder.members == nil { builder.members = [:] }
        return KeyedEncodingContainer(KeyedBuilderContainer<Key>(builder: builder))
    }

    func unkeyedContainer() -> UnkeyedEncodingContainer {
        if builder.items == nil { builder.items = [] }
        return UnkeyedBuilderContainer(builder: builder)
    }

    func singleValueContainer() -> SingleValueEncodingContainer { SingleBuilderContainer(builder: builder) }
}

private func number(_ d: Double) throws -> JSONValue {
    guard d.isFinite else { throw JSONValueCodingFailure.notFinite }
    return .number(d)
}

private func number(_ f: Float) throws -> JSONValue {
    guard f.isFinite, let d = Double(f.description) else { throw JSONValueCodingFailure.notFinite }
    return .number(d)
}

private struct SingleBuilderContainer: SingleValueEncodingContainer {
    let builder: Builder
    var codingPath: [CodingKey] { [] }

    func encodeNil() throws { builder.leaf = .null }
    func encode(_ value: Bool) throws { builder.leaf = .bool(value) }
    func encode(_ value: String) throws { builder.leaf = .string(value) }
    func encode(_ value: Double) throws { builder.leaf = try number(value) }
    func encode(_ value: Float) throws { builder.leaf = try number(value) }
    func encode(_ value: Int) throws { builder.leaf = .number(Double(value)) }
    func encode(_ value: Int8) throws { builder.leaf = .number(Double(value)) }
    func encode(_ value: Int16) throws { builder.leaf = .number(Double(value)) }
    func encode(_ value: Int32) throws { builder.leaf = .number(Double(value)) }
    func encode(_ value: Int64) throws { builder.leaf = .number(Double(value)) }
    func encode(_ value: UInt) throws { builder.leaf = .number(Double(value)) }
    func encode(_ value: UInt8) throws { builder.leaf = .number(Double(value)) }
    func encode(_ value: UInt16) throws { builder.leaf = .number(Double(value)) }
    func encode(_ value: UInt32) throws { builder.leaf = .number(Double(value)) }
    func encode(_ value: UInt64) throws { builder.leaf = .number(Double(value)) }
    func encode<T: Encodable>(_ value: T) throws {
        switch try encodePart(value) {
        case .value(let v): builder.leaf = v
        case .builder(let b):
            builder.leaf = b.leaf
            builder.members = b.members
            builder.items = b.items
        }
    }
}

private struct KeyedBuilderContainer<Key: CodingKey>: KeyedEncodingContainerProtocol {
    let builder: Builder
    var codingPath: [CodingKey] { [] }

    private func put(_ key: Key, _ value: JSONValue) { builder.members?[key.stringValue] = .value(value) }

    private func nested(_ key: Key) -> Builder {
        let child = Builder()
        builder.members?[key.stringValue] = .builder(child)
        return child
    }

    func encodeNil(forKey key: Key) throws { put(key, .null) }
    func encode(_ value: Bool, forKey key: Key) throws { put(key, .bool(value)) }
    func encode(_ value: String, forKey key: Key) throws { put(key, .string(value)) }
    func encode(_ value: Double, forKey key: Key) throws { put(key, try number(value)) }
    func encode(_ value: Float, forKey key: Key) throws { put(key, try number(value)) }
    func encode(_ value: Int, forKey key: Key) throws { put(key, .number(Double(value))) }
    func encode(_ value: Int8, forKey key: Key) throws { put(key, .number(Double(value))) }
    func encode(_ value: Int16, forKey key: Key) throws { put(key, .number(Double(value))) }
    func encode(_ value: Int32, forKey key: Key) throws { put(key, .number(Double(value))) }
    func encode(_ value: Int64, forKey key: Key) throws { put(key, .number(Double(value))) }
    func encode(_ value: UInt, forKey key: Key) throws { put(key, .number(Double(value))) }
    func encode(_ value: UInt8, forKey key: Key) throws { put(key, .number(Double(value))) }
    func encode(_ value: UInt16, forKey key: Key) throws { put(key, .number(Double(value))) }
    func encode(_ value: UInt32, forKey key: Key) throws { put(key, .number(Double(value))) }
    func encode(_ value: UInt64, forKey key: Key) throws { put(key, .number(Double(value))) }
    func encode<T: Encodable>(_ value: T, forKey key: Key) throws { builder.members?[key.stringValue] = try encodePart(value) }

    func nestedContainer<NestedKey: CodingKey>(keyedBy keyType: NestedKey.Type, forKey key: Key) -> KeyedEncodingContainer<NestedKey> {
        ValueEncoder(builder: nested(key)).container(keyedBy: keyType)
    }

    func nestedUnkeyedContainer(forKey key: Key) -> UnkeyedEncodingContainer { ValueEncoder(builder: nested(key)).unkeyedContainer() }
    func superEncoder() -> Encoder {
        let child = Builder()
        builder.members?["super"] = .builder(child)
        return ValueEncoder(builder: child)
    }
    func superEncoder(forKey key: Key) -> Encoder { ValueEncoder(builder: nested(key)) }
}

private struct UnkeyedBuilderContainer: UnkeyedEncodingContainer {
    let builder: Builder
    var codingPath: [CodingKey] { [] }
    var count: Int { builder.items?.count ?? 0 }

    private func put(_ value: JSONValue) { builder.items?.append(.value(value)) }

    private func nested() -> Builder {
        let child = Builder()
        builder.items?.append(.builder(child))
        return child
    }

    func encodeNil() throws { put(.null) }
    func encode(_ value: Bool) throws { put(.bool(value)) }
    func encode(_ value: String) throws { put(.string(value)) }
    func encode(_ value: Double) throws { put(try number(value)) }
    func encode(_ value: Float) throws { put(try number(value)) }
    func encode(_ value: Int) throws { put(.number(Double(value))) }
    func encode(_ value: Int8) throws { put(.number(Double(value))) }
    func encode(_ value: Int16) throws { put(.number(Double(value))) }
    func encode(_ value: Int32) throws { put(.number(Double(value))) }
    func encode(_ value: Int64) throws { put(.number(Double(value))) }
    func encode(_ value: UInt) throws { put(.number(Double(value))) }
    func encode(_ value: UInt8) throws { put(.number(Double(value))) }
    func encode(_ value: UInt16) throws { put(.number(Double(value))) }
    func encode(_ value: UInt32) throws { put(.number(Double(value))) }
    func encode(_ value: UInt64) throws { put(.number(Double(value))) }
    func encode<T: Encodable>(_ value: T) throws { builder.items?.append(try encodePart(value)) }

    func nestedContainer<NestedKey: CodingKey>(keyedBy keyType: NestedKey.Type) -> KeyedEncodingContainer<NestedKey> {
        ValueEncoder(builder: nested()).container(keyedBy: keyType)
    }

    func nestedUnkeyedContainer() -> UnkeyedEncodingContainer { ValueEncoder(builder: nested()).unkeyedContainer() }
    func superEncoder() -> Encoder { ValueEncoder(builder: nested()) }
}

extension JSONValue {
    public init<T: Encodable>(encoding value: T) {
        do { self = try encodePart(value).resolved } catch { self = .null }
    }

    public func decoded<T: Decodable>(as type: T.Type = T.self) -> T? {
        try? decodeValue(type, self)
    }
}
