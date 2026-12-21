import SwiftUI
import GameCore

struct PlayerBadgeLine: View {
    var hallOfFame = false
    var supporter = false
    var badges: [String] = []
    var badgeTexts: [String] = []

    static func isEmpty(hallOfFame: Bool, supporter: Bool, badges: [String], badgeTexts: [String]) -> Bool {
        !hallOfFame && !supporter && badges.isEmpty && badgeTexts.isEmpty
    }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            line(pills: 2)
            line(pills: 1)
            line(pills: 0)
        }
        .frame(minHeight: 36, alignment: .leading)
    }

    private func line(pills: Int) -> some View {
        HStack(spacing: 0) {
            if hallOfFame { HallOfFameMark() }
            ForEach(badges, id: \.self) { (id: String) in
                if let b = ProfileBadge(rawValue: id) { ProfileBadgeMark(badge: b) }
            }
            if supporter { SupporterMark() }
            ForEach(badgeTexts.prefix(pills), id: \.self) { (t: String) in MBPill(text: t, direction: .flat).padding(.leading, MB.Space.xs) }
        }
    }
}
