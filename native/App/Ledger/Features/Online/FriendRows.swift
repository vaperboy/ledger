import SwiftUI

struct FriendLine: View {
    var player: PlayerProfile
    var status: (Date) -> String

    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { (ctx: TimelineViewDefaultContext) in
            content(now: ctx.date)
        }
    }

    private func content(now: Date) -> some View {
        HStack(spacing: MB.Space.m) {
            ZStack(alignment: .bottomTrailing) {
                if player.relation != .you, PlayerLookArt.backdrop(player.avatarLook) != nil {
                    PlayerBackdropTile(name: player.displayName, colour: player.avatarColour, look: player.avatarLook, size: 40)
                } else {
                    PlayerAvatar(player: player, size: 40)
                }
                if player.isOnline(now: now) {
                    Circle().fill(MB.gain).frame(width: 8, height: 8)
                        .mbLivePulse(true)
                        .accessibilityHidden(true)
                }
            }
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                HStack(spacing: MB.Space.xs) {
                    Text(player.displayName).mbText(.name).fixedSize(horizontal: false, vertical: true)
                    if let flair = PlayerLookArt.flair(player.avatarLook) { FlairMark(reward: flair, size: 18, glows: false) }
                }
                let line: String = status(now)
                if !line.isEmpty {
                    Text(line).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: MB.Space.s)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, MB.Space.m)
        .frame(minHeight: MB.Space.row)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}
