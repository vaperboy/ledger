import Foundation
import SwiftUI

/// The shared rates readable from non-UI code (the startup market) without hopping to the main actor.
enum ServerWorldRates {
    nonisolated(unsafe) static var gainsTax: Double?
}

/// Holds the country's election, president and policy as the server has them. Online the World screens read only this;
/// offline nothing here is used and the local rules version runs.
@MainActor
final class ServerWorldStore: ObservableObject {
    static let shared = ServerWorldStore()

    enum Phase: Equatable { case idle, loading, ready, failed(String) }

    @Published private(set) var phase: Phase = .idle
    @Published private(set) var state: ServerElection?
    @Published private(set) var country: ServerCountry?
    @Published private(set) var busy = false
    /// Set when a refresh failed but older data is still shown.
    @Published private(set) var staleNote: String?

    private var lastRefresh: Date?
    private static let minGap: TimeInterval = 45

    var service: SupabaseOnlineService? { OnlineBackend.shared as? SupabaseOnlineService }

    /// True only with a real server and a signed-in adult player; otherwise the World runs on the local rules.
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

    /// Reads the world again; calls within a short gap are skipped unless forced, so heartbeats stay cheap.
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

    /// Runs one player action on the server, then reads the world again. Returns the problem's words, or nil when it worked.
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
