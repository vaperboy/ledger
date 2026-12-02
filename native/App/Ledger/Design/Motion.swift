import SwiftUI
import UIKit

enum Motion {
    @MainActor static var tapAnimation: Animation { .easeOut(duration: 0.12).speed(MBMotion.speed) }
    @MainActor static var quickAnimation: Animation { .easeInOut(duration: 0.22).speed(MBMotion.speed) }
    @MainActor static var moveAnimation: Animation { .spring(response: 0.32, dampingFraction: 0.86).speed(MBMotion.speed) }
    @MainActor static var revealAnimation: Animation { .easeOut(duration: 0.6).speed(MBMotion.speed) }
    @MainActor static var sizeAnimation: Animation { .spring(response: 0.38, dampingFraction: 0.82).speed(MBMotion.speed) }
    static let quickSeconds: Double = 0.22
    static let sheetLeaveSeconds: Double = 0.45
    static let hiddenScale: CGFloat = 0.94

    static let celebrateSeconds: Double = 1.5
    static let revealSeconds: Double = 0.6
    static let pulseSeconds: Double = 1.2

    static func animate<R>(_ animation: Animation?, _ body: () throws -> R) rethrows -> R {
        try SwiftUI.withAnimation(animation, body)
    }

    @MainActor static func still(_ rm: Bool) -> Bool { rm || MBMotionContext.shared.lowPower }

    @MainActor static func standard(_ rm: Bool) -> Animation? { rm ? MBMotion.resolved(.fade) : quickAnimation }
    @MainActor static func arrive(_ rm: Bool) -> Animation? { rm ? MBMotion.resolved(.fade) : moveAnimation }
    @MainActor static func tap(_ rm: Bool) -> Animation? { rm ? MBMotion.resolved(.fade) : tapAnimation }
    @MainActor static func quick(_ rm: Bool) -> Animation? { rm ? MBMotion.resolved(.fade) : quickAnimation }
    @MainActor static func move(_ rm: Bool) -> Animation? { rm ? MBMotion.resolved(.fade) : moveAnimation }
    @MainActor static func size(_ rm: Bool) -> Animation? { rm ? MBMotion.resolved(.fade) : sizeAnimation }
    @MainActor static func reveal(_ rm: Bool) -> Animation? { rm ? MBMotion.resolved(.fade) : revealAnimation }
    @MainActor static func run(_ rm: Bool, _ body: () -> Void) {
        SwiftUI.withAnimation(rm ? MBMotion.resolved(.fade) : quickAnimation, body)
    }
}

struct PressableStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        MBPressStyle().makeBody(configuration: configuration)
    }
}
