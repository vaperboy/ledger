import SwiftUI
import GameCore
import Simulation

struct HomeProfileButton: View {
    @Environment(GameStore.self) var store
    @ObservedObject private var local = ProfileLocal.shared
    var engine: GameEngine

    var body: some View {
        let info: PlayerLevel.Info = engine.playerLevel
        let name: String = local.name.isEmpty ? engine.state.player.name : local.name
        Button { MBHaptics.play(.tick); store.openProfile() } label: {
            VStack(spacing: 3) {
                ProfilePicture(name: name, size: 36)
                    .overlay(alignment: .bottomTrailing) {
                        Text("\(info.level)")
                            .font(.system(size: 10, weight: .bold)).foregroundStyle(Theme.accentInk)
                            .padding(.horizontal, 4).frame(minWidth: 16, minHeight: 16)
                            .background(Capsule().fill(Theme.gold))
                            .offset(x: 8, y: 5)
                    }
                ProgressLine(fraction: info.progress, tint: Theme.gold, height: 3).frame(width: 36)
            }
            .frame(width: 44, height: 48)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel("Profile, level \(info.level)")
        .accessibilityHint("Opens your profile")
        .accessibilityIdentifier("home-profile")
    }
}

struct HomeRoundButton: View {
    var glyph: String
    var label: String
    var badge: Int = 0
    var identifier: String
    var action: () -> Void

    var body: some View {
        Button { MBHaptics.play(.tick); action() } label: {
            LedgerGlyph(glyph: glyph, size: Theme.Icon.medium, tint: Theme.ink)
                .frame(width: 40, height: 40)
                .liquidGlassCircle()
                .overlay(alignment: .topTrailing) { RedBubble(count: badge, size: .small).offset(x: 6, y: -6) }
                .frame(width: 44, height: 44)
                .contentShape(Circle())
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel(label)
        .accessibilityValue(badge > 0 ? "\(badge) waiting" : "")
        .accessibilityIdentifier(identifier)
    }
}
