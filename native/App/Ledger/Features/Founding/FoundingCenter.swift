import SwiftUI

@MainActor @Observable final class FoundingCenter {
    static let shared = FoundingCenter()

    enum Phase { case idle, playing, ready, travelling }

    private(set) var moment: FoundingMoment.Summary?
    private(set) var phase: Phase = .idle
    var engineReady = true
    var targets: [Int: CGRect] = [:]
    private(set) var arriving: Int?
    @ObservationIgnored private var events: MBEventCenter?

    var isActive: Bool { moment != nil }
    var holdsSetup: Bool { moment?.first == true }

    func begin(_ m: FoundingMoment.Summary, events: MBEventCenter) {
        moment = m
        phase = .playing
        arriving = nil
        targets = [:]
        self.events = events
        events.beginTask("founding")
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
    }

    func landed() {
        moment = nil
        phase = .idle
        arriving = nil
        targets = [:]
        events?.endTask("founding")
        events = nil
    }
}

extension View {
    func foundingArrival(companyID: Int) -> some View {
        onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame in
            if FoundingCenter.shared.isActive { FoundingCenter.shared.targets[companyID] = frame }
        }
        .opacity(FoundingCenter.shared.arriving == companyID ? 0 : 1)
    }
}
