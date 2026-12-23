import SwiftUI

struct ProfileSocialCard: View {
    let friends: [PlayerProfile]?
    @Environment(OnlineSession.self) private var online

    private static let faces = 6

    var body: some View {
        MBCardSection("Friends and groups") {
            MBRowStack {
                friendsRow
                groupsRow
            }
        }
    }

    @ViewBuilder private var friendsRow: some View {
        if online.isSignedIn {
            NavigationLink { FriendsScreen() } label: {
                VStack(alignment: .leading, spacing: 0) {
                    MBRow(title: "Friends", subtitle: friends?.isEmpty == true ? "Add your first friend" : nil, chevron: true,
                          leading: { MBIconWell(icon: .personPlus) },
                          trailing: {
                              if let list = friends, !list.isEmpty { MBCountText(value: Double(list.count)).mbText(.rowFigure, color: MB.ink) }
                          })
                    if let list = friends, !list.isEmpty { faceStrip(list) }
                }
            }
            .buttonStyle(MBRowButtonStyle())
            .accessibilityIdentifier("profile-add-friend")
        } else {
            MBRow(title: "Friends", subtitle: "Shown once you are online", leading: { MBIconWell(icon: .personPlus, color: MB.inkFaint) })
        }
    }

    private func faceStrip(_ list: [PlayerProfile]) -> some View {
        HStack(spacing: MB.Space.s) {
            ForEach(Array(list.prefix(Self.faces))) { (p: PlayerProfile) in
                PlayerFace(identity: PlayerIdentity(profile: p), size: 36)
            }
            Spacer(minLength: 0)
        }
        .padding(.bottom, MB.Space.m)
        .accessibilityHidden(true)
    }

    private var groupsRow: some View {
        NavigationLink { PlayerGroupsScreen() } label: {
            MBRow(title: "Player groups", subtitle: "Find a group or start your own", chevron: true,
                  leading: { MBIconWell(icon: .team) }, trailing: { EmptyView() })
        }
        .buttonStyle(MBRowButtonStyle())
        .accessibilityIdentifier("profile-player-groups")
    }
}
