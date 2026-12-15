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
