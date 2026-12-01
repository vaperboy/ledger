import Foundation

struct WriteQueueStore: Sendable {
    var directory: URL

    init(directory: URL = WriteQueueStore.defaultDirectory) { self.directory = directory }

    static var defaultDirectory: URL {
        let base: URL = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first ?? FileManager.default.temporaryDirectory
        return base.appendingPathComponent("Ledger", isDirectory: true)
    }

    private struct Stored: Codable {
        var accountID: String
        var queue: WriteQueue
    }

    private static let prefix = "online-queue-"

    func fileURL(accountID: String) -> URL { directory.appendingPathComponent(Self.prefix + accountID + ".json") }

    func save(_ queue: WriteQueue, accountID: String) {
        let kept: WriteQueue = queue.queueableOnly
        guard !kept.items.isEmpty else { remove(accountID: accountID); return }
        guard let data = try? JSONEncoder().encode(Stored(accountID: accountID, queue: kept)) else { return }
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try? data.write(to: fileURL(accountID: accountID), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    func load(accountID: String) -> WriteQueue {
        guard let data = try? Data(contentsOf: fileURL(accountID: accountID)),
              let stored = try? JSONDecoder().decode(Stored.self, from: data),
              stored.accountID == accountID else { return WriteQueue() }
        return stored.queue
    }

    func remove(accountID: String) { try? FileManager.default.removeItem(at: fileURL(accountID: accountID)) }

    func discardOthers(keeping accountID: String?) {
        guard let names = try? FileManager.default.contentsOfDirectory(atPath: directory.path) else { return }
        let keep: String? = accountID.map { Self.prefix + $0 + ".json" }
        for name in names where name.hasPrefix(Self.prefix) && name != keep {
            try? FileManager.default.removeItem(at: directory.appendingPathComponent(name))
        }
    }
}
