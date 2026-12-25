import Foundation
import GameCore
import Businesses
import Simulation

extension GameStore {
    var tutorialStep: TutorialStep? { engine?.tutorialStep }
    var tutorialActive: Bool { tutorialStep != nil }

    func tutorialSaw(_ place: TutorialPlace) {
        guard tutorialActive else { return }
        act { (e: inout GameEngine) in e.tutorialSaw(place) }
        noteTutorialDone()
    }

    func tutorialPass(_ step: TutorialStep) {
        guard tutorialStep == step else { return }
        act { (e: inout GameEngine) in e.tutorialAdvance(from: step) }
        noteTutorialDone()
    }

    func tutorialSettle() {
        if tutorialActive, FirstRunFlags.seen(FirstRunFlags.skipTutorial) {
            FirstRunFlags.clear(FirstRunFlags.skipTutorial)
            tutorialFinish(quiet: true)
        }
        guard engine?.tutorialNeedsSettle == true else { return }
        act { (e: inout GameEngine) in e.settleTutorial() }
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
        Analytics.shared.tutorialDone()
        MBHaptics.play(.outcomeGood)
        MBSound.play(.outcomeGood)
        tell("", "You did it! Now run your business.", tone: "good")
        postUnlocks()
    }
}
