import Foundation
import GameCore
import Businesses
import Simulation

extension GameStore {
    var tutorialStep: TutorialStep? { engine?.tutorialStep }
    var tutorialActive: Bool { tutorialStep != nil }

    func routeChanged() {
        guard tutorialActive else { return }
        Task { @MainActor [weak self] in self?.noteTutorialRoute() }
    }

    func noteTutorialRoute() {
        guard let step = tutorialStep else { return }
        let top: NavRoute? = path(for: tab).last
        switch step {
        case .openCompany:
            guard top?.companyID != nil else { return }
            act { (e: inout GameEngine) in e.tutorialSaw(.company) }
        case .openInbox, .readInbox:
            guard levelOpen(.phone) else { tutorialFinish(quiet: true); return }
            guard step == .openInbox, showsApp(.inbox) else { return }
            act { (e: inout GameEngine) in e.tutorialSaw(.inbox) }
        case .claimGoal:
            if !levelOpen(.goals) { tutorialFinish(quiet: true) }
            return
        default:
            return
        }
        noteTutorialDone()
    }

    func tutorialFinish(quiet: Bool = false) {
        guard tutorialActive else { return }
        if quiet, let e = engine { UserDefaults.standard.set(true, forKey: GameStore.tutorialDoneKey(e.state)) }
        act { (e: inout GameEngine) in e.tutorialFinish() }
        noteTutorialDone()
    }

    nonisolated static func tutorialDoneKey(_ s: GameState) -> String { "firstRun.tutorialDone." + saveID(s) }

    func tutorialReplay() {
        if let e = engine { UserDefaults.standard.removeObject(forKey: GameStore.tutorialDoneKey(e.state)) }
        act { (e: inout GameEngine) in e.tutorialRestart() }
    }

    func noteTutorialDone() {
        guard tutorialStep == nil, let e = engine else { return }
        let key: String = GameStore.tutorialDoneKey(e.state)
        guard !UserDefaults.standard.bool(forKey: key) else { return }
        UserDefaults.standard.set(true, forKey: key)
        MBHaptics.play(.outcomeGood)
        MBSound.play(.outcomeGood)
        tell("", "Tutorial done. Play out your first week.", tone: "good")
    }
}
