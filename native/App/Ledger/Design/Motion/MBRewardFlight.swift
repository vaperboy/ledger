import SwiftUI

@MainActor
@Observable
final class MBRewardFlight {
    static let shared = MBRewardFlight()

    enum Destination { case storeTab, cabinet }

    struct Flight: Identifiable {
        let id = UUID()
        let item: Unlockable
        let from: CGRect
        let to: Destination?
    }

    private(set) var flights: [Flight] = []

    func lift(_ item: Unlockable, from: CGRect) {
        add(Flight(item: item, from: from, to: nil))
    }

    func send(_ item: Unlockable, from: CGRect, to: Destination) {
        add(Flight(item: item, from: from, to: to))
    }

    func land(_ id: UUID) {
        flights.removeAll { $0.id == id }
    }

    private func add(_ flight: Flight) {
        flights.append(flight)
        if flights.count > 8 { flights.removeFirst(flights.count - 8) }
    }
}
