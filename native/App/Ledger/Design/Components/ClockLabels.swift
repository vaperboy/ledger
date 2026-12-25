import SwiftUI
import GameCore

enum ClockMark: Equatable, Sendable {
    case real, game

    var icon: MBIcon { self == .real ? .clock : .calendar }
    var spoken: String { self == .real ? "Real time" : "Your game days" }
}

struct ClockMarkView: View {
    var mark: ClockMark
    var color: Color = MB.inkSoft
    var size: CGFloat = 13

    var body: some View {
        MBIconView(mark.icon, size: size, color: color)
            .accessibilityLabel(mark.spoken)
    }
}

enum GraceWords {
    static var blocked: String {
        "Not open to you yet: you are new, or had money trouble. It opens within \(RealTimeWords.days(4)) of getting clear."
    }
}

private struct ClockLine: View {
    var mark: ClockMark
    var text: String
    var role: MBTextRole
    var color: Color
    var identifier: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: MB.Space.xs) {
            ClockMarkView(mark: mark, color: color)
            Text(text).mbText(role, color: color).fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(identifier)
    }
}

struct RealTimeLabel: View {
    var text: String
    var role: MBTextRole = .caption
    var color: Color = MB.inkSoft
    var identifier: String = "real-time"

    init(_ text: String, role: MBTextRole = .caption, color: Color = MB.inkSoft, identifier: String = "real-time") {
        self.text = text
        self.role = role
        self.color = color
        self.identifier = identifier
    }

    var body: some View { ClockLine(mark: .real, text: text, role: role, color: color, identifier: identifier) }
}

struct GameDaysLabel: View {
    var text: String
    var role: MBTextRole = .caption
    var color: Color = MB.inkSoft
    var identifier: String = "game-days"

    init(_ text: String, role: MBTextRole = .caption, color: Color = MB.inkSoft, identifier: String = "game-days") {
        self.text = text
        self.role = role
        self.color = color
        self.identifier = identifier
    }

    var body: some View { ClockLine(mark: .game, text: text, role: role, color: color, identifier: identifier) }
}
