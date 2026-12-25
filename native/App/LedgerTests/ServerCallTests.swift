import XCTest
import OnlineLogic
@testable import Ledger

struct ServerCallScan {
    private(set) var functions: [String: Set<String>] = [:]
    private(set) var actions: [String: Set<String>] = [:]
    private(set) var problems: [String] = []
    private(set) var callsChecked = 0
    private(set) var actionsChecked = 0

    init(repository: URL) throws {
        for file in try Self.files(repository.appendingPathComponent("supabase/migrations"), suffix: ".sql") {
            let sql: String = Self.replace(try String(contentsOf: file, encoding: .utf8), #"--[^\n]*"#, with: "")
            readFunctions(sql)
            readActions(sql)
        }
        for file in try Self.files(repository.appendingPathComponent("native/App/Ledger"), suffix: ".swift") {
            let swift: String = try String(contentsOf: file, encoding: .utf8)
            checkCalls(swift, file.lastPathComponent)
            checkActions(swift, file.lastPathComponent)
        }
    }

    private static func files(_ root: URL, suffix: String) throws -> [URL] {
        let names: [String] = try FileManager.default.subpathsOfDirectory(atPath: root.path)
        return names.filter { $0.hasSuffix(suffix) }.sorted().map { root.appendingPathComponent($0) }
    }

    private static func replace(_ text: String, _ pattern: String, with: String) -> String {
        text.replacingOccurrences(of: pattern, with: with, options: .regularExpression)
    }

    private static func matches(_ text: String, _ pattern: String) -> [(groups: [String], range: Range<String.Index>)] {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return [] }
        return regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { (m: NSTextCheckingResult) in
            guard let range = Range(m.range, in: text) else { return nil }
            let groups: [String] = (0..<m.numberOfRanges).map { (i: Int) -> String in Range(m.range(at: i), in: text).map { String(text[$0]) } ?? "" }
            return (groups, range)
        }
    }

    private static func inside(_ text: String, openingAt start: String.Index) -> [String] {
        var depth = 0
        var quoted = false
        var escaped = false
        var parts: [String] = []
        var current = ""
        for c in text[start...] {
            if quoted {
                if escaped { escaped = false } else if c == "\\" { escaped = true } else if c == "\"" || c == "'" { quoted = false }
            } else if c == "\"" || c == "'" {
                quoted = true
            } else if c == "(" || c == "[" || c == "{" {
                depth += 1
                if depth == 1 { continue }
            } else if c == ")" || c == "]" || c == "}" {
                depth -= 1
                if depth == 0 { break }
            } else if c == ",", depth == 1 {
                parts.append(current)
                current = ""
                continue
            }
            current.append(c)
        }
        parts.append(current)
        return parts.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
    }

    private static func keys(_ text: String, dictionaryAt start: String.Index) -> [String] {
        inside(text, openingAt: start).compactMap { (entry: String) -> String? in matches(entry, #"^"(\w+)"\s*:"#).first?.groups[1] }
    }

    private mutating func readFunctions(_ sql: String) {
        let pattern = #"\b(create\s+(?:or\s+replace\s+)?function|drop\s+function(?:\s+if\s+exists)?|alter\s+function)\s+(?:(\w+)\.)?(\w+)\s*(\()?"#
        for match in Self.matches(sql, pattern) {
            let verb: String = match.groups[1].lowercased()
            let schema: String = match.groups[2].lowercased()
            guard schema.isEmpty || schema == "public" else { continue }
            let name: String = match.groups[3].lowercased()
            if verb.hasPrefix("drop") { functions[name] = nil; continue }
            if verb.hasPrefix("alter") {
                let rest: Substring = sql[match.range.upperBound...].prefix { $0 != ";" }
                if rest.contains("rename to") || rest.contains("set schema") { functions[name] = nil }
                continue
            }
            guard !match.groups[4].isEmpty else { continue }
            let open: String.Index = sql.index(before: match.range.upperBound)
            let parameters: [String] = Self.inside(sql, openingAt: open).compactMap { (parameter: String) -> String? in
                var words: [String] = parameter.lowercased().split { $0.isWhitespace }.map(String.init)
                if words.first == "out" { return nil }
                if words.first == "in" || words.first == "inout" { words.removeFirst() }
                return words.count > 1 ? words[0] : nil
            }
            functions[name, default: []].formUnion(parameters)
        }
    }

    private mutating func readActions(_ sql: String) {
        guard sql.contains("private.dispatch") else { return }
        let starts = Self.matches(sql, #"when\s+'(\w+)'\s+then"#)
        for (index, match) in starts.enumerated() {
            let end: String.Index = index + 1 < starts.count ? starts[index + 1].range.lowerBound : sql.endIndex
            var body = String(sql[match.range.upperBound..<end])
            if let stop = body.range(of: "else raise") { body = String(body[..<stop.lowerBound]) }
            if let stop = body.range(of: "$a$") { body = String(body[..<stop.lowerBound]) }
            guard body.contains("public.") else { continue }
            actions[match.groups[1]] = Set(Self.matches(body, #"\ba\s*->>?\s*'(\w+)'"#).map { $0.groups[1] })
        }
    }

    private mutating func checkCalls(_ swift: String, _ file: String) {
        var callers = #"\b(?:rpcData|profileRPC)\(\s*"(\w+)"|\bstatus\(of:\s*"(\w+)""#
        if file == "SupabaseAssociations.swift" { callers += #"|\bcall\(\s*"(\w+)""# }
        if file == "CityServicesOnline.swift" { callers += #"|return\s*\(\s*"(city_\w+)""# }
        var allowed: Set<String> = []
        let found = Self.matches(swift, callers)
        for match in found {
            let name: String = match.groups.dropFirst().first { !$0.isEmpty } ?? ""
            callsChecked += 1
            guard let parameters = functions[name] else { problems.append("\(file): no server function \(name)"); continue }
            allowed.formUnion(parameters)
            let rest: Substring = swift[match.range.upperBound...]
            guard let gap = Self.matches(String(rest.prefix(12)), #"^\s*,\s*\["#).first else { continue }
            let open: String.Index = swift.index(match.range.upperBound, offsetBy: gap.groups[0].count - 1)
            for key in Self.keys(swift, dictionaryAt: open) where !parameters.contains(key) {
                problems.append("\(file): \(name) has no argument \(key)")
            }
        }
        guard !found.isEmpty else { return }
        for match in Self.matches(swift, #""(p_\w+)"\s*(?::|\]\s*=[^=])"#) where !allowed.contains(match.groups[1]) {
            problems.append("\(file): no function called here has argument \(match.groups[1])")
        }
    }

    private mutating func checkActions(_ swift: String, _ file: String) {
        let pattern = #"(?:\bop:\s*|\bop\s*=\s*|LateGameOps\.run\(\s*|\bsharedMoneyOp\(\s*|\bmoney\(\s*)"(\w+)""#
        var allowed: Set<String> = []
        for match in Self.matches(swift, pattern) {
            let name: String = match.groups[1]
            if Self.answeredByItsOwnCall(swift, at: match.range.lowerBound) { continue }
            actionsChecked += 1
            guard let parameters = actions[name] else { problems.append("\(file): the server has no action \(name)"); continue }
            allowed.formUnion(parameters)
            let rest = String(swift[match.range.upperBound...].prefix(80))
            guard let gap = Self.matches(rest, #"^\s*,\s*(?:price:\s*[\w.]+\s*,\s*)?(?:args:\s*)?\["#).first else { continue }
            let open: String.Index = swift.index(match.range.upperBound, offsetBy: gap.groups[0].count - 1)
            for key in Self.keys(swift, dictionaryAt: open) where !parameters.contains(key) {
                problems.append("\(file): action \(name) does not read \(key)")
            }
        }
        guard !allowed.isEmpty else { return }
        var built: [String] = Self.matches(swift, #"\bargs\["(\w+)"\]"#).map { $0.groups[1] }
        for match in Self.matches(swift, #"\bargs\s*:\s*\[String\s*:\s*JSONScalar\]\s*=\s*\["#) {
            built += Self.keys(swift, dictionaryAt: swift.index(before: match.range.upperBound))
        }
        for key in built where !allowed.contains(key) {
            problems.append("\(file): no action sent here reads \(key)")
        }
    }

    private static func answeredByItsOwnCall(_ swift: String, at index: String.Index) -> Bool {
        guard let spec = swift.range(of: "WriteSpec(", options: .backwards, range: swift.startIndex..<index),
              swift.distance(from: spec.upperBound, to: index) < 40 else { return false }
        return inside(swift, openingAt: swift.index(before: spec.upperBound)).contains { $0.hasPrefix("call:") }
    }
}

final class ServerCallTests: XCTestCase {
    private var repository: URL {
        (0..<4).reduce(URL(fileURLWithPath: #filePath)) { (url: URL, _: Int) -> URL in url.deletingLastPathComponent() }
    }

    func testEveryServerCallNamesAFunctionAndArgumentsThatExist() throws {
        let scan = try ServerCallScan(repository: repository)
        XCTAssertGreaterThan(scan.callsChecked, 300)
        XCTAssertGreaterThan(scan.actionsChecked, 40)
        XCTAssertEqual(scan.problems, [], scan.problems.joined(separator: "\n"))
    }

    func testTheRowThePlayerSawIsSentNested() {
        let spec = WriteSpec(op: "market_buy", args: ["listing": .string("l")], label: "", scope: "", overlay: nil,
                             expect: (table: "market_listings", id: "l", rev: 3))
        XCTAssertEqual(spec.wireArgs["expect"], .object(["table": .string("market_listings"), "id": .string("l"), "rev": .number(3)]))
    }
}
