import SwiftUI
import Countries
import GameCore
import Simulation

struct ProfileLevelLine: View {
    let summary: ProfileSummary
    let seal: Double
    @Environment(\.mbPalette) private var palette

    private var progressText: String {
        summary.level.xpForNext > 0 ? "\(summary.level.xpIntoLevel.whole) / \(summary.level.xpForNext.whole)" : ""
    }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            top
            bar
        }
        .frame(maxWidth: .infinity, minHeight: MB.Space.touch, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Level \(summary.level.level), \(summary.rank). \(summary.xpLine)")
        .accessibilityIdentifier("profile-level")
    }

    private var top: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
                level
                toNext
                Spacer(minLength: MB.Space.s)
                Text(progressText).mbText(.rowFigure).fixedSize()
            }
            VStack(alignment: .leading, spacing: 0) {
                level
                toNext
                Text(progressText).mbText(.rowFigure)
            }
        }
    }

    private var level: some View {
        Text("Level \(summary.level.level)").mbText(.cardTitle).scaleEffect(seal)
    }

    private var toNext: some View {
        Text(summary.xpLine).mbText(.caption, color: MB.inkSoft)
    }

    private var bar: some View {
        let shown: CGFloat = CGFloat(min(max(summary.level.progress.isFinite ? summary.level.progress : 0, 0), 1))
        return Capsule().fill(palette.track)
            .frame(height: MB.Space.snug)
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
            if LaterFeatures.offers(.trophiesAndCollections) { trophies }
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
                  leading: { MBIconView(.trophy, size: 20, color: MB.brass) }, trailing: { EmptyView() })
        }
        .buttonStyle(MBRowButtonStyle())
        .accessibilityIdentifier("profile-trophies-all")
    }

    @ViewBuilder private var friendsRow: some View {
        if online.isSignedIn {
            let unread: Int = ChatUnreadCounts.shared.total
            NavigationLink { FriendsScreen() } label: {
                MBRow(title: friendsTitle, subtitle: unread > 0 ? unread.countText("unread message") : friends?.isEmpty == true ? "Add your first friend" : "Requests, search and gifts", chevron: true,
                      leading: { MBIconView(.team, size: 20, color: MB.brass) }, trailing: { strip })
            }
            .buttonStyle(MBRowButtonStyle())
            .accessibilityIdentifier("profile-add-friend")
            .task(id: online.accountID) { if let me = online.accountID { ChatUnreadCounts.shared.start(accountID: me) } }
        } else {
            NavigationLink { FriendsScreen() } label: {
                MBRow(title: "Friends", subtitle: online.canLink || online.isGuest ? "Sign in to add friends" : "Shown once you are online", chevron: true,
                      leading: { MBIconView(.team, size: 20, color: MB.brass) }, trailing: { EmptyView() })
            }
            .buttonStyle(MBRowButtonStyle())
            .accessibilityIdentifier("profile-add-friend")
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
