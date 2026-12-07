import SwiftUI
import Observation
import Simulation

struct NextDayBarSummary: Equatable, Sendable {
    var day: Int
    var title: String
    var subtitle: String
    var hold: DayHold?
    var gameOver: Bool

    static let placeholder = NextDayBarSummary(day: 1, title: "Next day", subtitle: "Day 1 of 7", hold: nil, gameOver: false)

    static func make(_ e: GameEngine, hold: DayHold?) -> NextDayBarSummary {
        let day: Int = min(7, e.state.day + 1)
        let over: Bool = e.state.isGameOver
        if over { return NextDayBarSummary(day: day, title: "Game over", subtitle: "Day \(day) of 7", hold: nil, gameOver: true) }
        if let hold { return NextDayBarSummary(day: day, title: hold.title, subtitle: hold.detail, hold: hold, gameOver: false) }
        let title: String = e.state.day == 6 ? "Close the week" : "Next day"
        return NextDayBarSummary(day: day, title: title, subtitle: "Day \(day) of 7", hold: nil, gameOver: false)
    }
}

@MainActor @Observable
final class HomeBarModel {
    var summary: NextDayBarSummary = .placeholder
}

@MainActor @Observable
final class HomeTurnPlayer {
    var dialProgress: Double = 0
    @ObservationIgnored private var dialTask: Task<Void, Never>?

    func phaseChanged(_ phase: MBDayTurn.Phase, reduceMotion: Bool) {
        switch phase {
        case .idle:
            dialTask?.cancel()
            dialProgress = 0
        case .dusk:
            startDial(reduceMotion: reduceMotion)
        case .posting, .dawn:
            break
        }
    }

    func landed() {
        dialTask?.cancel()
        var t = Transaction()
        t.disablesAnimations = true
        withTransaction(t) { dialProgress = 0 }
    }

    private func startDial(reduceMotion: Bool) {
        dialTask?.cancel()
        dialProgress = 0
        if reduceMotion {
            dialProgress = 1
            return
        }
        dialTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(100))
            guard !Task.isCancelled else { return }
            withAnimation(MBMotion.timed(.easeInOut, 0.30)) { self?.dialProgress = 1 }
        }
    }
}
