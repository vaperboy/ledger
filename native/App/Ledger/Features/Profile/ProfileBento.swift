import SwiftUI
import Countries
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

struct ProfileLinks: View {
    let summary: ProfileSummary
    let friends: [PlayerProfile]?
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online

    private static let faces = 4

    private var friendsTitle: String {
        guard let list = friends, !list.isEmpty else { return "Friends" }
        return list.count == 1 ? "1 friend" : "\(list.count) friends"
    }

    var body: some View {
        MBRowStack {
            trophies
            friendsRow
        }
        .mbCard()
    }

    private var trophies: some View {
        Button {
            MBHaptics.play(.tick)
            store.push(.trophies)
        } label: {
            MBRow(title: "\(Figures.counted(summary.trophyCount, "trophy", "trophies"))", subtitle: "of \(summary.trophyTotal)", chevron: true,
                  leading: { MBIconWell(icon: .trophy) }, trailing: { EmptyView() })
        }
        .buttonStyle(MBRowButtonStyle())
        .accessibilityIdentifier("profile-trophies-tile")
    }

    @ViewBuilder private var friendsRow: some View {
        if online.isSignedIn {
            NavigationLink { FriendsScreen() } label: {
                MBRow(title: friendsTitle, subtitle: friends?.isEmpty == true ? "Add your first friend" : "Requests, search and gifts", chevron: true,
                      leading: { MBIconWell(icon: .team) }, trailing: { strip })
            }
            .buttonStyle(MBRowButtonStyle())
            .accessibilityIdentifier("profile-add-friend")
        } else {
            MBRow(title: "Friends", subtitle: "Shown once you are online", leading: { MBIconWell(icon: .team) }, trailing: { EmptyView() })
        }
    }

    @ViewBuilder private var strip: some View {
        if let list = friends, !list.isEmpty {
            HStack(spacing: -MB.Space.s) {
                ForEach(Array(list.prefix(Self.faces))) { (p: PlayerProfile) in
                    PlayerFace(identity: PlayerIdentity(profile: p), size: MB.Space.xl)
                }
            }
            .accessibilityHidden(true)
        }
    }
}
