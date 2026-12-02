import Foundation
import Observation
import UIKit

/// Switches that let a test, or the hidden gallery, open a screen, fire an event, slow animation or force Reduce Motion.
@MainActor @Observable
final class TestHooks {
    static let shared = TestHooks()

    var slow: Double
    var reduceMotion: Bool?
    let openRoute: String?
    let launchEvent: String?
    let eventDelay: Double
    let calm: Bool
    var showGameOver: Bool
    var gallerySection: String?
    var startupsPart: String?
    let urlsAllowed: Bool
    let firstLaunch: Bool
    var forceTitle = false
    let net: NetMode?
    let netFor: Double

    /// The gallery is available in debug builds and in TestFlight builds, never in the App Store build.
    static var galleryAllowed: Bool {
        #if DEBUG
        return true
        #else
        return Bundle.main.appStoreReceiptURL?.lastPathComponent == "sandboxReceipt"
        #endif
    }

    private init() {
        let a: [String] = ProcessInfo.processInfo.arguments
        func value(_ flag: String) -> String? {
            guard let i = a.firstIndex(of: flag), i + 1 < a.count else { return nil }
            return a[i + 1]
        }
        slow = min(20, max(1, value("-ui-slow").flatMap { Double($0) } ?? 1))
        switch value("-ui-reduce-motion") {
        case "YES": reduceMotion = true
        case "NO": reduceMotion = false
        default: reduceMotion = nil
        }
        var route: String? = value("-ui-open")
        if route == nil && a.contains("-popupGallery") { route = "gallery:popups" }
        if route == nil && a.contains("-gallery") { route = "gallery" }
        openRoute = route
        launchEvent = value("-ui-event")
        eventDelay = value("-ui-event-delay").flatMap { Double($0) } ?? 2.0
        calm = a.contains("-ui-calm")
        showGameOver = a.contains("-showcase-gameover")
        gallerySection = nil
        startupsPart = nil
        urlsAllowed = a.contains("-showcase")
        firstLaunch = a.contains("-showcase") && a.contains("-ui-first-launch")
        net = a.contains("-showcase") ? value("-ui-net").flatMap { NetMode(rawValue: $0) } : nil
        netFor = value("-ui-net-for").flatMap { Double($0) } ?? 0
    }

    /// Slows every window layer so UIKit pushes and sheets follow the slow-motion factor.
    func applyWindowSpeed() {
        for scene in UIApplication.shared.connectedScenes {
            guard let ws = scene as? UIWindowScene else { continue }
            for w in ws.windows { w.layer.speed = Float(1 / slow) }
        }
    }
}
