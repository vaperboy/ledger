import SwiftUI
import GameCore
import Countries
import Property

struct FundingInviteScreen: View {
    var model: FundingModel
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online: OnlineSession?

    private var look: PlayerLook { FundingLook.current }

    var body: some View {
        LookPage(title: "Invite friends", detail: model.funding?.label ?? "") {
            VStack(alignment: .leading, spacing: MB.Space.m) {
                if let f = model.funding {
                    FundingHeading(title: "Bring your friends", detail: "The more who give, the sooner \(["stadium", "theatre", "station", "mill", "airport", "bridge", "centre"].contains(f.kind) ? "the \(f.kind)" : "it") is built.")
                    card(f)
                    list
                    if let link = FundingLink.url(model.ref) {
                        ShareLink(item: "Fund \(f.label) with me: \(link.absoluteString)") { FundingFace(label: "Share a link", filled: false) }
                            .accessibilityIdentifier("funding-share")
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityIdentifier("funding-invite-page")
        .task { if let online { await model.loadFriends(online: online) } }
    }

    private func card(_ f: CityFunding) -> some View {
        let raised: Int = max(f.raised, f.stateShare)
        let target: Double = Double(max(1, f.target))
        return HStack(spacing: MB.Space.m) {
            FundingPicture(kind: f.kind, height: 54).frame(width: 90)
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                Text(f.label).mbText(.name, color: look.ink)
                Text("\(store.compact(Double(raised))) of \(store.compact(Double(f.target)))").mbText(.caption, color: look.soft)
                FundingBar(first: Double(f.stateShare) / target, second: Double(max(0, raised - f.stateShare)) / target,
                           firstColour: FundingColours.government, secondColour: look.accent, height: 8)
            }
        }
        .padding(MB.Space.m)
        .background(RoundedRectangle(cornerRadius: MB.Radius.stage, style: .continuous).fill(look.tile))
    }

    @ViewBuilder private var list: some View {
        if let failure = model.friendsFailure, model.friends == nil {
            MBEmptyState.error(title: failure, retry: { Task { if let online { await model.loadFriends(online: online) } } })
        } else if let friends = model.friends {
            VStack(alignment: .leading, spacing: 0) {
                FundingSection(title: "Your friends", side: "\(friends.filter { $0.invited }.count) invited")
                if friends.isEmpty {
                    BuildNote(text: "You have no friends in the game yet.")
                    NavigationLink { FriendsScreen() } label: { FundingFace(label: "Add friends", filled: false) }
                        .buttonStyle(MBScalePressStyle(scale: 0.97))
                        .accessibilityIdentifier("funding-add-friends")
                }
                ForEach(friends) { (friend: FundingFriend) in row(friend) }
            }
        } else {
            MBSkeletonCard(kind: .strip)
        }
    }

    private func row(_ friend: FundingFriend) -> some View {
        let country: String = (try? CountryBook.bundled())?.countries.first { (c: Country) -> Bool in c.code == friend.player.countryCode }?.name ?? ""
        let level: String = friend.player.level.map { "level \($0)" } ?? ""
        let line: String = friend.gave > 0 ? "Gave \(store.amount(Double(friend.gave)))" : [friend.town.map { $0.capitalized } ?? country, level].filter { !$0.isEmpty }.joined(separator: ", ")
        return HStack(spacing: MB.Space.s) {
            FundingRow(title: friend.player.displayName, detail: line) { PlayerFace(identity: PlayerIdentity(profile: friend.player), size: 40) }
            if friend.gave > 0 {
                Text("Joined").mbText(.buttonS, color: look.soft)
            } else if friend.invited {
                Text("Invited").mbText(.buttonS, color: look.soft)
            } else {
                Button {
                    if let online { Task { await model.invite(friend, online: online, store: store) } }
                } label: {
                    Text("Invite")
                        .mbText(.buttonS, color: look.buttonInk)
                        .padding(.horizontal, MB.Space.l)
                        .frame(minHeight: MB.Space.touch)
                        .background(Capsule().fill(look.button))
                }
                .buttonStyle(MBScalePressStyle(scale: 0.95))
                .disabled(model.busy)
                .accessibilityIdentifier("funding-invite-\(friend.id)")
            }
        }
    }
}
