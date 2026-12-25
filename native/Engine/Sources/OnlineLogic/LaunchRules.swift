import Foundation

public struct OfflineEvidence: Equatable, Sendable {
    public var firstProbeFinished: Bool
    public var failedProbes: Int
    public var pathSatisfied: Bool
    public var requestFailed: Bool
    public var secondsSinceActive: Double

    public init(firstProbeFinished: Bool, failedProbes: Int, pathSatisfied: Bool, requestFailed: Bool, secondsSinceActive: Double) {
        self.firstProbeFinished = firstProbeFinished
        self.failedProbes = failedProbes
        self.pathSatisfied = pathSatisfied
        self.requestFailed = requestFailed
        self.secondsSinceActive = secondsSinceActive
    }
}

public enum OfflineVerdict {
    public static let probeTimeout: Double = 8
    public static let settleSeconds: Double = 4
    public static let failedProbesNeeded = 2

    public static func confirmed(_ e: OfflineEvidence) -> Bool {
        guard e.firstProbeFinished else { return false }
        guard e.secondsSinceActive >= settleSeconds else { return false }
        guard e.failedProbes >= failedProbesNeeded else { return false }
        return !e.pathSatisfied || e.requestFailed
    }
}

public enum WelcomeBackRule {
    public static let awaySeconds: Double = 180

    public static func shouldShow(leftAt: Double, now: Double, awaySeconds: Double = WelcomeBackRule.awaySeconds) -> Bool {
        guard leftAt > 0, now >= leftAt else { return false }
        return now - leftAt >= awaySeconds
    }
}

public enum StartSurface: Equatable, Sendable { case blocked, loading, title, menu, game }

public enum StartEvent: Equatable, Sendable { case continued, deepLink, newGame, noSavedGame, returnedFromBackground, asked }

public enum NewGameStep: Equatable, Sendable { case terms, signIn, founder }

public enum StartRule {
    public static func newGameStep(termsAccepted: Bool, mustSignIn: Bool) -> NewGameStep {
        if !termsAccepted { return .terms }
        return mustSignIn ? .signIn : .founder
    }

    public static func showsSignInGate(mustSignIn: Bool, surface: StartSurface) -> Bool { mustSignIn && surface == .game }

    public static func opensAtLaunch(testLaunch: Bool, asked: Bool) -> Bool { asked || !testLaunch }

    public static func menuOpen(_ open: Bool, after event: StartEvent) -> Bool {
        switch event {
        case .returnedFromBackground: return open
        case .asked: return true
        case .continued, .deepLink, .newGame, .noSavedGame: return false
        }
    }

    public static func surface(blocked: Bool, loading: Bool, hasGame: Bool, menuOpen: Bool) -> StartSurface {
        if blocked { return .blocked }
        if loading { return .loading }
        if !hasGame { return .title }
        return menuOpen ? .menu : .game
    }
}

public enum AwayDuration {
    public static func text(seconds: Double) -> String {
        let minutes: Int = max(1, Int(seconds / 60))
        if minutes < 60 { return minutes == 1 ? "1 minute" : "\(minutes) minutes" }
        let hours: Int = minutes / 60
        if hours < 48 { return hours == 1 ? "1 hour" : "\(hours) hours" }
        return "\(hours / 24) days"
    }
}

public enum LoadingProgress {
    public static func fraction(saveLoaded: Bool, engineReady: Bool, onlineReady: Bool, homeReady: Bool) -> Double {
        var f = 0.1
        if saveLoaded { f += 0.3 }
        if engineReady { f += 0.25 }
        if onlineReady { f += 0.25 }
        if homeReady { f = 1 }
        return min(1, f)
    }
}
