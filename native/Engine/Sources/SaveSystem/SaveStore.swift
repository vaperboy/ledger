import Foundation
import GameCore
import Businesses

public final class SaveStore: @unchecked Sendable {
    public let directory: URL
    public let backupCount: Int
    private let fm = FileManager.default

    public init(directory: URL, backupCount: Int = 6) throws {
        self.directory = directory
        self.backupCount = backupCount
        try fm.createDirectory(at: directory, withIntermediateDirectories: true)
        try fm.createDirectory(at: importsDirectory, withIntermediateDirectories: true)
        try fm.createDirectory(at: backupsDirectory, withIntermediateDirectories: true)
    }

    var importsDirectory: URL { directory.appendingPathComponent("Imports", isDirectory: true) }
    var keptDirectory: URL { directory.appendingPathComponent("Kept", isDirectory: true) }
    var backupsDirectory: URL { directory.appendingPathComponent("Backups", isDirectory: true) }
    func url(slot: String) -> URL { directory.appendingPathComponent("\(slot).ledgersave") }
    func previousURL(slot: String) -> URL { directory.appendingPathComponent("\(slot).previous.ledgersave") }

    public func summary(of state: GameState, trades: any TradeCatalogProviding, now: Date = Date()) -> SaveSummary {
        SaveSummary(playerName: state.player.name, countryCode: state.homeCountryCode, week: state.week,
                    netWorth: state.netWorthHistory.last ?? 0, companies: state.liveCompanies.count, savedAt: now,
                    companyName: state.liveCompanies.first?.name, day: state.day, trend: Array(state.netWorthHistory.suffix(30)))
    }

    public func save(_ state: GameState, slot: String = "current", summary: SaveSummary) throws {
        var written = state
        SaveGrowth.cap(&written)
        written.rest[StateKey.saveVersion] = .number(Double(NativeSaveFormat.currentVersion))
        let envelope = SaveEnvelope(format: NativeSaveFormat.formatName, version: NativeSaveFormat.currentVersion,
                                    savedAt: ISO8601DateFormatter().string(from: summary.savedAt), summary: summary, state: written)
        let data = try JSONEncoder().encode(envelope)
        let target = url(slot: slot)
        let temp = directory.appendingPathComponent(".\(slot).writing")
        try data.write(to: temp, options: .atomic)
        if fm.fileExists(atPath: target.path) {
            try? fm.removeItem(at: previousURL(slot: slot))
            try fm.copyItem(at: target, to: previousURL(slot: slot))
        }
        if rename(temp.path, target.path) != 0 { throw SaveError.unreadable("could not replace the save file") }
    }

    public func backup(_ state: GameState, summary: SaveSummary) throws {
        let name = "backup-week\(summary.week).ledgersave"
        let tmpSlot = "backup-tmp"
        try save(state, slot: tmpSlot, summary: summary)
        let dest = backupsDirectory.appendingPathComponent(name)
        try? fm.removeItem(at: dest)
        try fm.moveItem(at: url(slot: tmpSlot), to: dest)
        try? fm.removeItem(at: previousURL(slot: tmpSlot))
        let all = try fm.contentsOfDirectory(at: backupsDirectory, includingPropertiesForKeys: [.contentModificationDateKey])
            .sorted { ((try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast) > ((try? $1.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast) }
        for old in all.dropFirst(backupCount) { try? fm.removeItem(at: old) }
    }

    static func read(data: Data) throws -> (GameState, SaveSummary?) {
        guard let env = (try? JSONDecoder().decode(JSONValue.self, from: data))?.object, env["format"]?.string == NativeSaveFormat.formatName else { throw SaveError.notAGameSave }
        let version = try NativeSaveFormat.check(env)
        guard case .object(let raw)? = env["state"] else { throw SaveError.notAGameSave }
        let stateData = try JSONEncoder().encode(JSONValue.object(NativeSaveFormat.upgrade(raw, from: version)))
        var state = try JSONDecoder().decode(GameState.self, from: stateData)
        Authority.migrate(&state)
        OldPolicies.close(&state)
        ServiceHelp.cashOutStock(&state)
        let summary = try? JSONDecoder().decode(SaveSummary.self, from: JSONEncoder().encode(env["summary"] ?? .null))
        return (state, summary)
    }

    public func load(slot: String = "current") throws -> GameState {
        do { return try Self.read(data: Data(contentsOf: url(slot: slot))).0 }
        catch {
            if fm.fileExists(atPath: previousURL(slot: slot).path) { return try Self.read(data: Data(contentsOf: previousURL(slot: slot))).0 }
            throw error
        }
    }

    public func currentSummary() -> SaveSummary? { Self.summary(at: url(slot: "current")) }

    static func summary(at file: URL) -> SaveSummary? {
        guard let data = try? Data(contentsOf: file), let head = try? JSONDecoder().decode(SaveHead.self, from: data),
              head.format == NativeSaveFormat.formatName, (try? NativeSaveFormat.checked(head.version ?? NativeSaveFormat.unversioned)) != nil else { return nil }
        return head.summary
    }

    @discardableResult
    public func keepUnreadable(slot: String = "current", now: Date = Date()) -> Bool {
        let dir = directory.appendingPathComponent("Unreadable", isDirectory: true)
        let stamp = ISO8601DateFormatter().string(from: now).replacingOccurrences(of: ":", with: "-")
        guard (try? fm.createDirectory(at: dir, withIntermediateDirectories: true)) != nil else { return false }
        var kept = false
        for (u, tag) in [(url(slot: slot), "main"), (previousURL(slot: slot), "previous")] where fm.fileExists(atPath: u.path) {
            let dest = dir.appendingPathComponent("\(slot)-\(tag)-\(stamp).ledgersave")
            if (try? fm.copyItem(at: u, to: dest)) != nil { kept = true }
        }
        return kept
    }

    public func keepAside(text: String, tag: String, now: Date = Date()) throws -> URL {
        let file = try keptFile(tag: tag, type: "txt", now: now)
        try text.write(to: file, atomically: true, encoding: .utf8)
        return file
    }

    public func keepCurrentAside(slot: String = "current", tag: String, now: Date = Date()) throws -> URL? {
        guard hasSave(slot: slot) else { return nil }
        let file = try keptFile(tag: tag, type: "ledgersave", now: now)
        try fm.copyItem(at: url(slot: slot), to: file)
        return file
    }

    public func keptAside() -> [URL] {
        ((try? fm.contentsOfDirectory(at: keptDirectory, includingPropertiesForKeys: nil)) ?? []).sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    private func keptFile(tag: String, type: String, now: Date) throws -> URL {
        try fm.createDirectory(at: keptDirectory, withIntermediateDirectories: true)
        let stamp = ISO8601DateFormatter().string(from: now).replacingOccurrences(of: ":", with: "-")
        let name = "\(tag)-\(stamp)"
        let first = keptDirectory.appendingPathComponent("\(name).\(type)")
        return fm.fileExists(atPath: first.path) ? keptDirectory.appendingPathComponent("\(name)-\(UUID().uuidString.prefix(8)).\(type)") : first
    }

    public func hasSave(slot: String = "current") -> Bool { fm.fileExists(atPath: url(slot: slot).path) }

    @discardableResult
    public func importLegacy(text: String, now: Date = Date()) throws -> GameState {
        let state = try LegacyImporter.importText(text)
        let stamp = ISO8601DateFormatter().string(from: now).replacingOccurrences(of: ":", with: "-")
        try text.write(to: importsDirectory.appendingPathComponent("original-\(stamp).txt"), atomically: true, encoding: .utf8)
        return state
    }
}

private struct SaveEnvelope: Encodable {
    var format: String
    var version: Int
    var savedAt: String
    var summary: SaveSummary
    var state: GameState
}

private struct SaveHead: Decodable {
    var format: String?
    var version: Int?
    var summary: SaveSummary?
}

extension JSONValue {
}
