import SwiftUI
import Foundation
import Observation
import UIKit

@MainActor @Observable
final class TestHooks {
    static let shared = TestHooks()

    var slow: Double
    var reduceMotion: Bool?
    let openRoute: String?
    let launchEvent: String?
    let eventDelay: Double
    let calm: Bool
    let coachOff: Bool
    let keepSaves: Bool
    let coachUnpaced: Bool
    let noPrompts: Bool
    let automated: Bool
    let trackingPromptSkipped: Bool
    var showGameOver: Bool
    var gallerySection: String?
    let urlsAllowed: Bool
    let firstLaunch: Bool
    let requireApple: Bool
    let linkOffline: Bool
    let launchForce: String?
    let startMenuAsked: Bool
    let awaySample: Bool
    let net: NetMode?
    let feedbackPreview: Bool
    let windowWidth: Double?
    let netFor: Double

    static var galleryAllowed: Bool {
        #if DEBUG
        return true
        #else
        return false
        #endif
    }

    static func fireGalleryEvent(_ name: String, store: GameStore) -> Bool {
        #if DEBUG
        return EventGallery.fire(name, store: store)
        #else
        return false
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
        coachOff = a.contains("-showcase") && a.contains("-ui-coach-off")
        keepSaves = a.contains("-showcase") && a.contains("-ui-keep-saves")
        coachUnpaced = a.contains("-showcase") && a.contains("-ui-coach-unpaced")
        noPrompts = a.contains("-showcase") && a.contains("-ui-no-prompts")
        automated = a.contains { $0.hasPrefix("-showcase") || $0.hasPrefix("-ui-") || $0.hasPrefix("-seedSave") || $0 == "-gallery" || $0 == "-popupGallery" } || NSClassFromString("XCTestCase") != nil
        trackingPromptSkipped = a.contains("-showcase") || a.contains("-ui-no-tracking") || NSClassFromString("XCTestCase") != nil
        showGameOver = a.contains("-showcase-gameover")
        gallerySection = nil
        urlsAllowed = a.contains("-showcase")
        firstLaunch = a.contains("-showcase") && a.contains("-ui-first-launch")
        startMenuAsked = a.contains("-ui-menu")
        awaySample = a.contains("-ui-menu") && a.contains("-ui-away")
        feedbackPreview = a.contains("-showcase") && a.contains("-ui-feedback-admin")
        requireApple = a.contains("-showcase") && a.contains("-ui-require-apple")
        linkOffline = a.contains("-showcase") && a.contains("-ui-link-offline")
        launchForce = a.contains("-showcase") ? value("-ui-launch-force") : nil
        net = a.contains("-showcase") ? value("-ui-net").flatMap { NetMode(rawValue: $0) } : nil
        netFor = value("-ui-net-for").flatMap { Double($0) } ?? 0
        windowWidth = a.contains("-showcase") ? value("-ui-width").flatMap { Double($0) } : nil
    }

    func applyWindowSpeed() {
        for scene in UIApplication.shared.connectedScenes {
            guard let ws = scene as? UIWindowScene else { continue }
            for w in ws.windows { w.layer.speed = Float(1 / slow) }
        }
    }
}

struct TestWindowWidth: ViewModifier {
    @ViewBuilder func body(content: Content) -> some View {
        if let width = TestHooks.shared.windowWidth {
            content.frame(width: width).frame(maxWidth: .infinity)
        } else {
            content
        }
    }
}
