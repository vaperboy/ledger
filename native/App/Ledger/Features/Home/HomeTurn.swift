import SwiftUI
import Observation
import Simulation

struct NextDayBarSummary: Equatable, Sendable {
    var day: Int
    var title: String
    var subtitle: String
    var warning: String?
    var blockingID: Int?
    var gameOver: Bool

    static let placeholder = NextDayBarSummary(day: 1, title: "Next day", subtitle: "Day 1 of 7", warning: nil, blockingID: nil, gameOver: false)

    static func make(_ e: GameEngine) -> NextDayBarSummary {
        let day: Int = min(7, e.state.day + 1)
        let over: Bool = e.state.isGameOver
        let blocking: Int? = e.blockingMessage?.id
        let title: String = over ? "Game over" : blocking != nil ? "Answer first" : e.state.day == 6 ? "Close the week" : "Next day"
        var warning: String?
        if SessionHooks.cliffhanger(e.state), let exp = e.ownerDecisions.compactMap({ $0.expiresWeek }).min() {
            let weeks: Int = max(0, exp - e.state.week)
            warning = weeks <= 0 ? "A decision expires this week" : "A decision expires in \(weeks) weeks"
        }
        return NextDayBarSummary(day: day, title: title, subtitle: "Day \(day) of 7", warning: warning, blockingID: blocking, gameOver: over)
    }
}

@MainActor @Observable
final class HomeBarModel {
    var summary: NextDayBarSummary = .placeholder
}

enum HomeTurn {
    @MainActor static var shownDecisions: Set<Int> = []

    @MainActor static func decisionShown(_ id: Int) -> Bool { shownDecisions.contains(id) }
}

@MainActor @Observable
final class HomeTurnPlayer {
    var nightOpacity: Double = 0
    var dialProgress: Double = 0
    @ObservationIgnored private var dialTask: Task<Void, Never>?

    func phaseChanged(_ phase: MBDayTurn.Phase, reduceMotion: Bool) {
        switch phase {
        case .idle:
            dialTask?.cancel()
            nightOpacity = 0
            dialProgress = 0
        case .dusk:
            withAnimation(reduceMotion ? MBMotion.fade : .easeOut(duration: 0.25)) { nightOpacity = reduceMotion ? 0.3 : 1 }
            startDial(reduceMotion: reduceMotion)
        case .dawn:
            withAnimation(reduceMotion ? MBMotion.fade : .easeInOut(duration: 0.35)) { nightOpacity = 0 }
        case .night, .posting:
            break
        }
    }

    func skip() {
        dialTask?.cancel()
        withAnimation(MBMotion.fade) {
            nightOpacity = 0
            dialProgress = 1
        }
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
