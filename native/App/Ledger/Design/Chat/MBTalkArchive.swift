import Foundation
import Observation

@MainActor @Observable
final class MBTalkArchive {
    static let capacity = 200

    private(set) var talks: [String: MBTalk] = [:]
    @ObservationIgnored private var seenLines: [String: Int] = [:]
    @ObservationIgnored private var order: [String] = []
    @ObservationIgnored private var writing: Task<Void, Never>?

    private struct Stored: Codable {
        var talks: [MBTalk]
        var seen: [String: Int]
    }

    func upsert(_ talk: MBTalk) {
        if talks[talk.id] == nil { order.append(talk.id) }
        talks[talk.id] = talk
        trim()
    }

    func talk(id: String) -> MBTalk? { talks[id] }

    func markSeen(_ id: String, upTo line: Int) {
        seenLines[id] = max(seenLines[id] ?? 0, line)
    }

    func unseenCount(_ id: String) -> Int {
        guard let talk = talks[id] else { return 0 }
        return max(0, talk.messages.count - (seenLines[id] ?? 0))
    }

    func load(from folder: URL) {
        let url: URL = folder.appendingPathComponent("talks.json")
        guard let data = try? Data(contentsOf: url), let stored = try? JSONDecoder().decode(Stored.self, from: data) else { return }
        talks = Dictionary(stored.talks.map { ($0.id, $0) }, uniquingKeysWith: { _, last in last })
        order = stored.talks.map { $0.id }
        seenLines = stored.seen
    }

    @discardableResult
    func save(to folder: URL) -> Task<Void, Never> {
        let stored = Stored(talks: order.compactMap { talks[$0] }, seen: seenLines)
        let url: URL = folder.appendingPathComponent("talks.json")
        let previous: Task<Void, Never>? = writing
        let write = Task.detached(priority: .utility) {
            await previous?.value
            guard let data = try? JSONEncoder().encode(stored) else { return }
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try? data.write(to: url, options: .atomic)
        }
        writing = write
        return write
    }

    private func trim() {
        var extra: Int = talks.count - Self.capacity
        guard extra > 0 else { return }
        for finished in [true, false] {
            for id in order where extra > 0 {
                guard let t = talks[id], (t.status == .resolved || t.status == .closed) == finished else { continue }
                talks[id] = nil
                seenLines[id] = nil
                extra -= 1
            }
            order.removeAll { talks[$0] == nil }
        }
    }
}
