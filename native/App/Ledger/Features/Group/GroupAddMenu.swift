import SwiftUI
import GameCore

enum GroupAddDestination: String, Identifiable, Hashable {
    case newCompany, franchise
    var id: String { rawValue }
    var route: NavRoute {
        switch self {
        case .newCompany: return .newCompany
        case .franchise: return .franchises
        }
    }
}

struct GroupAddMenu: View {
    var onPick: (GroupAddDestination) -> Void
    var only: [GroupAddDestination] = [.newCompany, .franchise]

    var body: some View {
        VStack(spacing: MB.Space.s) {
            if only.contains(.newCompany) { tile(.newCompany, icon: .plus, title: "New company", line: "Any trade, any city", id: "group-add-company") }
            if only.contains(.franchise) { tile(.franchise, icon: .handshake, title: "Take a franchise", line: "Open offers from brands and other players", id: "group-add-franchise") }
        }
    }

    private func tile(_ d: GroupAddDestination, icon: MBIcon, title: String, line: String, id: String) -> some View {
        Button { MBHaptics.play(.tick); onPick(d) } label: {
            HStack(spacing: MB.Space.m) {
                MBIconView(icon, size: 20, color: MB.brass)
                    .frame(width: 44, height: 44)
                    .mbWell(radius: 22)
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(title).mbText(.name, color: MB.ink)
                    Text(line).mbText(.caption, color: MB.inkSoft)
                }
                Spacer(minLength: MB.Space.s)
            }
            .padding(.horizontal, MB.Space.l)
            .frame(maxWidth: .infinity, minHeight: 84, alignment: .leading)
            .mbCard()
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityIdentifier(id)
    }
}
