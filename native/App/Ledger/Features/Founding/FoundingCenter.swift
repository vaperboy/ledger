import SwiftUI
import Observation

/// The founding moment that is on screen, and where its card should land on Home.
@MainActor @Observable
final class FoundingCenter {
    static let shared = FoundingCenter()

    enum Phase { case idle, playing, ready, travelling }

    private(set) var moment: FoundingMoment.Summary?
    private(set) var phase: Phase = .idle
    var engineReady = true
    var targets: [Int: CGRect] = [:]
    private(set) var arriving: Int?

    var isActive: Bool { moment != nil }
    var holdsSetup: Bool { moment?.first == true }

    func begin(_ m: FoundingMoment.Summary) {
        moment = m
        phase = .playing
    }

    func attach(companyID: Int) {
        moment?.companyID = companyID
    }

    func choreographyDone() {
        phase = .ready
    }

    func leave(store: GameStore) {
        phase = .travelling
        arriving = moment?.companyID
        store.selectTab(.company)
        landed()
    }

    func landed() {
        moment = nil
        phase = .idle
        arriving = nil
    }
}
