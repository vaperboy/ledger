import Foundation
import Simulation

extension GameStore {
    var tutorialStep: TutorialStep? { engine?.tutorialStep }
    var tutorialActive: Bool { tutorialStep != nil }

    /// Runs on the next main-loop turn, so a navigation change never publishes inside a view update.
    func routeChanged() {
        guard tutorialActive else { return }
        Task { @MainActor [weak self] in self?.noteTutorialRoute() }
    }

    /// Navigation is the action for the screen-opening steps: whatever opened the company or the Inbox, the guide hears it here.
    func noteTutorialRoute() {
        guard let step = tutorialStep else { return }
        let top: NavRoute? = path(for: tab).last
        switch step {
        case .openCompany:
            guard top?.companyID != nil else { return }
            act { (e: inout GameEngine) in e.tutorialSaw(.company) }
        case .openInbox:
            guard showsApp(.inbox) else { return }
            act { (e: inout GameEngine) in e.tutorialSaw(.inbox) }
        default:
            return
        }
        noteTutorialDone()
    }

    func tutorialFinish(quiet: Bool = false) {
        guard tutorialActive else { return }
        if quiet, let e = engine { UserDefaults.standard.set(true, forKey: "firstRun.tutorialDone." + GameStore.saveID(e.state)) }
        act { (e: inout GameEngine) in e.tutorialFinish() }
        noteTutorialDone()
    }

    func tutorialReplay() {
        act { (e: inout GameEngine) in e.tutorialRestart() }
    }

    func noteTutorialDone() {
        guard tutorialStep == nil, let e = engine else { return }
        let key: String = "firstRun.tutorialDone." + GameStore.saveID(e.state)
        guard !UserDefaults.standard.bool(forKey: key) else { return }
        UserDefaults.standard.set(true, forKey: key)
        MBHaptics.play(.outcomeGood)
        MBSound.play(.outcomeGood)
        tell("", "Tutorial done. Play out your first week.", tone: "good")
    }
}
