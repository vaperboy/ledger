import SwiftUI
import GameCore
import Simulation

struct ProfileLevelButton: View {
    let summary: ProfileSummary
    let seal: Double
    let onOpen: () -> Void
    @Environment(\.mbPalette) private var palette

    private var progressText: String {
        summary.level.xpForNext > 0 ? "\(summary.level.xpIntoLevel) / \(summary.level.xpForNext)" : ""
    }

    var body: some View {
        Button {
            MBHaptics.play(.tick)
            onOpen()
        } label: {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                top
                bar
                Text(summary.xpLine).mbText(.caption, color: MB.inkSoft)
            }
            .frame(maxWidth: .infinity, minHeight: MB.Space.touch, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityLabel("Level \(summary.level.level), \(summary.rank). Shows every level and what it unlocks.")
        .accessibilityIdentifier("profile-level")
    }

    private var top: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
                level
                rank
                Spacer(minLength: MB.Space.s)
                Text(progressText).mbText(.cardFigure).fixedSize()
            }
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                level
                rank
                Text(progressText).mbText(.cardFigure)
            }
        }
    }

    private var level: some View {
        Text("Level \(summary.level.level)").mbText(.momentTitle).scaleEffect(seal)
    }

    private var rank: some View {
        Text(summary.rank).mbText(.caption, color: MB.inkSoft)
    }

    private var bar: some View {
        let shown: CGFloat = CGFloat(min(max(summary.level.progress.isFinite ? summary.level.progress : 0, 0), 1))
        return Capsule().fill(palette.track)
            .frame(height: MB.Space.gutter)
            .overlay(alignment: .leading) {
                GeometryReader { (geo: GeometryProxy) in
                    Capsule().fill(MBInk(MB.brass)).frame(width: geo.size.width * shown)
                }
            }
            .accessibilityHidden(true)
    }
}

struct ProfileBento: View {
    let summary: ProfileSummary
    let friends: [PlayerProfile]?
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online
    @Environment(\.dynamicTypeSize) private var type

    private func figure(_ title: String) -> String {
        summary.card.figures.first { (f: PlayerCardFigure) -> Bool in f.title == title }?.value ?? ""
    }

    var body: some View {
        VStack(spacing: MB.Space.gutter) {
            first
            second
        }
    }

    private var first: some View {
        let layout: AnyLayout = type.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: MB.Space.gutter))
            : AnyLayout(HStackLayout(spacing: MB.Space.gutter))
        return layout {
            trophies
            VStack(spacing: MB.Space.gutter) {
                worth
                friendsTile
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private var second: some View {
        let layout: AnyLayout = type.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: MB.Space.gutter))
            : AnyLayout(HStackLayout(spacing: MB.Space.gutter))
        return layout {
            ProfileTile(tone: .plum, value: figure("Companies"), label: "Companies").accessibilityElement(children: .combine)
            ProfileTile(tone: .plum, value: figure("Weeks played"), label: "Weeks played").accessibilityElement(children: .combine)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private var trophies: some View {
        Button {
            MBHaptics.play(.tick)
            store.push(.trophies)
        } label: {
            ProfileTile(tone: .amber, value: "\(summary.trophyCount) trophies", label: "of \(summary.trophyTotal)", icon: .trophy, large: true)
        }
        .buttonStyle(MBPressStyle())
        .accessibilityLabel("\(summary.trophyCount) trophies of \(summary.trophyTotal)")
        .accessibilityIdentifier("profile-trophies-tile")
    }

    private var worth: some View {
        ProfileTile(tone: .plum, value: figure("Net worth"), label: "Net worth")
            .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var friendsTile: some View {
        if online.isSignedIn {
            NavigationLink { FriendsScreen() } label: { ProfileFriendsFace(friends: friends) }
                .buttonStyle(MBPressStyle())
                .accessibilityLabel("Friends, \(friends?.count ?? 0)")
                .accessibilityIdentifier("profile-add-friend")
        } else {
            ProfileTile(tone: .pink, value: "Friends", label: "Shown once you are online")
                .accessibilityElement(children: .combine)
        }
    }
}

private struct ProfileFriendsFace: View {
    let friends: [PlayerProfile]?

    private static let faces = 4

    private var value: String {
        guard let list = friends, !list.isEmpty else { return "Friends" }
        return list.count == 1 ? "1 friend" : "\(list.count) friends"
    }

    var body: some View {
        ProfileTile(tone: .pink, value: value, label: friends?.isEmpty == true ? "Add your first friend" : "Requests, search and gifts")
            .overlay(alignment: .topTrailing) { strip }
    }

    @ViewBuilder private var strip: some View {
        if let list = friends, !list.isEmpty {
            HStack(spacing: -MB.Space.s) {
                ForEach(Array(list.prefix(Self.faces))) { (p: PlayerProfile) in
                    PlayerFace(identity: PlayerIdentity(profile: p), size: MB.Space.xl)
                }
            }
            .padding(MB.Space.s)
            .accessibilityHidden(true)
        }
    }
}
