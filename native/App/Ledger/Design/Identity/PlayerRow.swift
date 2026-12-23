import SwiftUI
import GameCore
import Simulation

struct PlayerRow<Trailing: View>: View {
    let identity: PlayerIdentity
    var worthTint: Color? = nil
    @ViewBuilder var trailing: () -> Trailing

    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.mbPalette) private var palette
    @Environment(\.mbAccent) private var accent

    var body: some View {
        HStack(spacing: MB.Space.m) {
            if let rank = identity.rank {
                Text("\(rank)").mbText(.rowFigure, color: identity.isYou ? MB.brassHi : MB.inkSoft)
                    .contentTransition(.numericText(value: Double(rank)))
                    .frame(minWidth: 32, alignment: .leading)
            }
            face
            if type.isAccessibilitySize {
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    words
                    worthLabel
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                words
                Spacer(minLength: MB.Space.s)
                worthLabel
            }
            trailing()
        }
        .padding(.vertical, MB.Space.s)
        .frame(minHeight: MB.Space.row)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            HStack(spacing: MB.Space.xs) {
                nameLabel
                if let flair { FlairMark(reward: flair, size: 18, glows: false) }
            }
            if let subline = identity.subline, !subline.isEmpty {
                Text(subline).mbText(.caption, color: MB.inkSoft).contentTransition(.opacity)
            }
        }
    }

    @ViewBuilder private var worthLabel: some View {
        if let worth = identity.worthText {
            Text(worth).mbText(.rowFigure, color: worthTint ?? MB.ink).lineLimit(1).minimumScaleFactor(0.6)
        }
    }

    @ViewBuilder private var nameLabel: some View {
        if identity.isYou {
            Text(identity.shownName)
                .mbText(.name, color: MB.brassHi)
                .padding(.horizontal, MB.Space.s)
                .padding(.vertical, MB.Space.xxs)
                .overlay(Capsule().strokeBorder(palette.ink(MB.brass, accent), lineWidth: MB.Stroke.hair))
        } else {
            Text(identity.name).mbText(.name).fixedSize(horizontal: false, vertical: true)
        }
    }

    private var face: some View {
        ZStack(alignment: .bottomTrailing) {
            PlayerFace(identity: identity, size: Self.faceSize)
            if identity.online {
                Circle().fill(palette.ink(MB.gain, accent)).frame(width: 8, height: 8)
                    .mbLivePulse(true)
                    .accessibilityHidden(true)
            }
        }
    }

    private var flair: SeasonReward? {
        if identity.isYou { return PlayerLookArt.ownFlair }
        return PlayerLookArt.flair(identity.lookCode)
    }

    static var faceSize: CGFloat { 36 }
}

extension PlayerRow where Trailing == EmptyView {
    init(identity: PlayerIdentity, worthTint: Color? = nil) {
        self.init(identity: identity, worthTint: worthTint) { EmptyView() }
    }
}

struct PlayerFace: View {
    let identity: PlayerIdentity
    var size: CGFloat

    var body: some View {
        switch identity.face {
        case .profile(let p): PlayerAvatar(player: p, size: size)
        case .named(let n): PlayerAvatar(name: n, isYou: identity.isYou, size: size)
        case .seeded(let colour, let seed, let look): PlayerAvatar(colour: colour, isYou: identity.isYou, size: size, seed: seed, look: look)
        }
    }
}

struct PlayerProfileRow<Trailing: View>: View {
    let player: PlayerProfile
    var status: ((Date) -> String)? = nil
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { (ctx: TimelineViewDefaultContext) in
            content(now: ctx.date)
        }
    }

    private func content(now: Date) -> some View {
        let line: String = status?(now) ?? player.subline(now: now)
        return PlayerRow(identity: PlayerIdentity(profile: player, online: player.isOnline(now: now), subline: line), trailing: trailing)
    }
}
