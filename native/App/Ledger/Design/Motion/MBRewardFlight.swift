import SwiftUI

@MainActor
@Observable
final class MBRewardFlight {
    enum Destination { case storeTab, cabinet }

    struct Flight: Identifiable {
        let id = UUID()
        let item: Unlockable
        let from: CGRect
        let to: Destination
    }

    static let shared = MBRewardFlight()

    private(set) var flights: [Flight] = []

    func send(_ item: Unlockable, from frame: CGRect, to destination: Destination) {
        guard flights.count < 8 else { return }
        let flight = Flight(item: item, from: frame, to: destination)
        flights.append(flight)
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(770))
            flights.removeAll { $0.id == flight.id }
        }
    }
}
