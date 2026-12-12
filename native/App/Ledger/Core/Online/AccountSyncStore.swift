import Foundation
import OnlineLogic

struct AccountSyncStore: Sendable {
    var directory: URL

    init(directory: URL = WriteQueueStore.defaultDirectory) { self.directory = directory }

    private struct Stored: Codable {
        var accountID: String
        var state: AccountSyncState
    }

    private static let prefix = "account-sync-"

    func fileURL(accountID: String) -> URL { directory.appendingPathComponent(Self.prefix + accountID + ".json") }

    func save(_ state: AccountSyncState, accountID: String) {
        guard let data = try? JSONEncoder().encode(Stored(accountID: accountID, state: state)) else { return }
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try? data.write(to: fileURL(accountID: accountID), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    func load(accountID: String) -> AccountSyncState {
        guard let data = try? Data(contentsOf: fileURL(accountID: accountID)),
              let stored = try? JSONDecoder().decode(Stored.self, from: data),
              stored.accountID == accountID else { return AccountSyncState() }
        return stored.state
    }

    func remove(accountID: String) { try? FileManager.default.removeItem(at: fileURL(accountID: accountID)) }
}
