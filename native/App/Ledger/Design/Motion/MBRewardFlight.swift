import SwiftUI

@MainActor @Observable final class MBRewardFlight {
    static let shared = MBRewardFlight()

    enum Target: Hashable { case storeTab }

    struct Flight: Identifiable {
        let id = UUID()
        let item: Unlockable
        let from: CGRect
        let target: Target
        let delay: Double
        let travels: Bool
    }

    var storeTabFrame: CGRect?
    private(set) var flights: [Flight] = []
    private(set) var storeLandings = 0
    @ObservationIgnored private var arrivals: [UUID: @MainActor () -> Void] = [:]

    func send(_ item: Unlockable, from: CGRect, to target: Target, delay: Double = 0, onArrive: @escaping @MainActor () -> Void = {}) {
        guard flights.count < 8, frame(of: target) != nil else {
            onArrive()
            return
        }
        let flight = Flight(item: item, from: from, target: target, delay: delay, travels: true)
        arrivals[flight.id] = onArrive
        flights.append(flight)
    }

    func lift(_ item: Unlockable, from: CGRect, delay: Double = 0, onDone: @escaping @MainActor () -> Void = {}) {
        guard flights.count < 8 else {
            onDone()
            return
        }
        let flight = Flight(item: item, from: from, target: .storeTab, delay: delay, travels: false)
        arrivals[flight.id] = onDone
        flights.append(flight)
    }

    func land(_ target: Target) {
        switch target {
        case .storeTab: storeLandings += 1
        }
    }

    func frame(of target: Target) -> CGRect? {
        switch target {
        case .storeTab: return storeTabFrame
        }
    }

    func finish(_ flight: Flight) {
        flights.removeAll { $0.id == flight.id }
        if flight.travels { land(flight.target) }
        arrivals.removeValue(forKey: flight.id)?()
    }
}

struct MBRewardFlightHost: View {
    private let flights = MBRewardFlight.shared

    var body: some View {
        GeometryReader { proxy in
            let origin = proxy.frame(in: .global).origin
            ZStack {
                ForEach(flights.flights) { (flight: MBRewardFlight.Flight) in
                    MBRewardFlightView(flight: flight, origin: origin)
                }
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct MBRewardFlightView: View {
    let flight: MBRewardFlight.Flight
    let origin: CGPoint

    @Environment(\.ledgerReduceMotion) private var reduceMotion
    @State private var lifted = false
    @State private var traveled = false
    @State private var faded = false

    private var start: CGPoint { CGPoint(x: flight.from.midX - origin.x, y: flight.from.midY - origin.y) }

    private var end: CGPoint {
        guard let f = MBRewardFlight.shared.frame(of: flight.target) else { return start }
        return CGPoint(x: f.midX - origin.x, y: f.midY - origin.y)
    }

    var body: some View {
        RewardThumb(item: flight.item, size: 44, opensPreview: false)
            .scaleEffect(traveled ? 0.3 : (lifted ? 1.15 : 1))
            .opacity(faded ? 0 : 1)
            .position(traveled ? end : start)
            .offset(y: lifted && !traveled ? -24 : 0)
            .task { run() }
    }

    private func run() {
        let finish: () -> Void = { MBRewardFlight.shared.finish(flight) }
        if reduceMotion {
            withAnimation(MBMotion.fade.delay(flight.delay), completionCriteria: .logicallyComplete) { faded = true } completion: { finish() }
            return
        }
        withAnimation(MBMotion.reward.delay(flight.delay), completionCriteria: .logicallyComplete) {
            lifted = true
        } completion: {
            if flight.travels {
                withAnimation(.linear(duration: 0.12).delay(0.28)) { faded = true }
                withAnimation(MBMotion.zoom, completionCriteria: .logicallyComplete) { traveled = true } completion: { finish() }
            } else {
                withAnimation(.easeOut(duration: 0.2), completionCriteria: .logicallyComplete) { faded = true } completion: { finish() }
            }
        }
    }
}
