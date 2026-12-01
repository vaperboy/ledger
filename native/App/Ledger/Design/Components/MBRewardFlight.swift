import SwiftUI

/// Lifts a reward thumbnail off the place it was claimed; an item thumbnail travels on to the Store tab.
@MainActor @Observable
final class MBRewardFlight {
    static let shared = MBRewardFlight()

    enum Destination { case storeTab }

    struct Flight: Identifiable {
        let id = UUID()
        let item: Unlockable
        let from: CGRect
        let to: Destination?
        let delay: Double
    }

    private(set) var flights: [Flight] = []

    func lift(_ item: Unlockable, from: CGRect?, delay: Double = 0) {
        add(Flight(item: item, from: from ?? .zero, to: nil, delay: delay))
    }

    func send(_ item: Unlockable, from: CGRect?, to: Destination, delay: Double = 0) {
        add(Flight(item: item, from: from ?? .zero, to: to, delay: delay))
    }

    func land(_ id: UUID) { flights.removeAll { (f: Flight) -> Bool in f.id == id } }

    private func add(_ f: Flight) { if f.from != .zero { flights.append(f) } }
}

struct MBRewardFlightLayer: View {
    @State private var model = MBRewardFlight.shared

    var body: some View {
        GeometryReader { (g: GeometryProxy) in
            let origin: CGPoint = g.frame(in: .global).origin
            ZStack(alignment: .topLeading) {
                ForEach(model.flights) { (f: MBRewardFlight.Flight) in
                    FlightThumb(flight: f, origin: origin, bottom: g.size.height) { model.land(f.id) }
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct FlightThumb: View {
    let flight: MBRewardFlight.Flight
    let origin: CGPoint
    let bottom: CGFloat
    let done: () -> Void
    @Environment(\.mbMotion) private var motion
    @State private var go = false
    @State private var started = false

    var body: some View {
        let travels: Bool = flight.to != nil
        let dy: CGFloat = motion.reduceMotion ? 0 : (travels ? bottom - flight.from.midY : -28)
        RewardThumb(item: flight.item, size: min(flight.from.height, 40), opensPreview: false)
            .scaleEffect(go && travels && !motion.reduceMotion ? 0.4 : 1)
            .opacity(started && !go ? 1 : 0)
            .position(x: flight.from.midX - origin.x, y: flight.from.midY - origin.y + (go ? dy : 0))
            .task {
                try? await Task.sleep(for: .seconds(flight.delay))
                started = true
                withAnimation(.easeOut(duration: travels ? 0.7 : 0.5).speed(MBMotion.speed)) { go = true }
                try? await Task.sleep(for: .seconds(0.8))
                done()
            }
    }
}
