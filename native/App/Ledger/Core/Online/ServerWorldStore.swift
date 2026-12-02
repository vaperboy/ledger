import Foundation
import SwiftUI

enum ServerWorldRates {
    nonisolated(unsafe) static var gainsTax: Double?
}

@MainActor
final class ServerWorldStore: ObservableObject {
    static let shared = ServerWorldStore()

    enum Phase: Equatable { case idle, loading, ready, failed(String) }

    @Published private(set) var phase: Phase = .idle
    @Published private(set) var state: ServerElection?
    @Published private(set) var country: ServerCountry?
    @Published private(set) var busy = false
    @Published private(set) var staleNote: String?

    private var lastRefresh: Date?
    private static let minGap: TimeInterval = 45

    var service: SupabaseOnlineService? { OnlineBackend.shared as? SupabaseOnlineService }

    func isLive(_ online: OnlineSession) -> Bool {
        service != nil && online.isSignedIn && online.status?.adultConfirmed == true
    }

    func isMe(_ id: String, _ online: OnlineSession) -> Bool {
        let mine: [String] = [online.accountID, online.profile?.id].compactMap { (s: String?) -> String? in s?.lowercased() }
        return mine.contains(id.lowercased())
    }

    func reset() {
        phase = .idle
        state = nil
        country = nil
        staleNote = nil
        lastRefresh = nil
        ServerWorldRates.gainsTax = nil
    }

    static func text(_ error: Error) -> String {
        if let e = error as? OnlineError, let t = e.errorDescription { return t }
        return "That did not work. Try again."
    }

    func refresh(store: GameStore?, force: Bool = false) async {
        guard let server = service else { return }
        if !force, let last = lastRefresh, Date().timeIntervalSince(last) < Self.minGap, state != nil { return }
        if state == nil { phase = .loading }
        do {
            let s: ServerElection = try await server.electionState()
            let c: ServerCountry = try await server.countryOverview(s.country)
            state = s
            country = c
            phase = .ready
            staleNote = nil
            lastRefresh = Date()
            ServerWorldRates.gainsTax = c.gainsTax
            store?.adoptServerRates(c)
        } catch {
            if state == nil { phase = .failed(Self.text(error)) } else { staleNote = "Could not refresh: " + Self.text(error) }
        }
    }

    func run(store: GameStore?, _ work: (SupabaseOnlineService) async throws -> Void) async -> String? {
        guard let server = service else { return "Sign in to use the shared world." }
        guard !busy else { return "One moment, the last step is still going through." }
        busy = true
        defer { busy = false }
        do {
            try await work(server)
        } catch {
            return Self.text(error)
        }
        await refresh(store: store, force: true)
        return nil
    }
}
