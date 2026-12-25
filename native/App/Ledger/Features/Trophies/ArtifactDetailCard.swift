import SwiftUI
import GameCore
import Simulation

struct ArtifactDetailCard: View {
    var item: ArtifactItem
    var onDone: () -> Void
    @Environment(GameStore.self) var store
    @Environment(OnlineSession.self) private var online
    @ObservedObject private var season = SeasonModel.shared
    @ObservedObject private var local = ProfileLocal.shared
    private let session = StoreSession.shared
    @State private var desk = PieceDesk()
    @State private var mode: Mode = .info
    @State private var friends: [PlayerProfile] = []
    @State private var friendsFailure: String?
    @State private var pending: PendingAction?
    @State private var problem: String?
    @State private var problemTone: Color = MB.loss

    enum Mode { case info, gift, company }

    var body: some View {
        let def: ArtifactDef? = ArtifactCatalog.def(item.defID)
        let card: CardDef? = CardCatalog.def(forItem: item.id)
        VStack(alignment: .leading, spacing: MB.Space.m) {
            switch mode {
            case .info: info(def, card).transition(.move(edge: .leading).combined(with: .opacity))
            case .gift: giftList.transition(.move(edge: .trailing).combined(with: .opacity))
            case .company: companyList.transition(.move(edge: .trailing).combined(with: .opacity))
            }
            if let problem { Text(problem).mbText(.caption, color: problemTone) }
        }
        .animation(MBMotion.enter, value: mode)
        .mbConfirm($pending)
        .mbSheetTitle(card?.name ?? def?.name ?? "Artifact")
        .mbSheetFooter { footer(card) }
    }

    @ViewBuilder private func info(_ def: ArtifactDef?, _ card: CardDef?) -> some View {
        let rarity: MBRarity? = (def?.rarity ?? card?.rarity).map { MBRarity($0) }
        VStack(spacing: MB.Space.m) {
            ZStack {
                if let card { CardFace(def: card, radius: MB.Radius.control, live: true).frame(width: 140, height: 140 * 0.62) }
                else if let def { ItemArt(artifact: def, size: 96) }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 120)
            .mbFixedWell(radius: MB.Radius.well)
            HStack(spacing: MB.Space.s) {
                if let rarity { MBPill(text: String(describing: rarity).capitalized) }
                Text(ArtifactCatalog.label(item)).mbText(.micro, color: MB.brass).monospacedDigit()
                if item.isFirstOwner { MBStatusPill(text: "First owner", state: .live) }
                Spacer(minLength: 0)
            }
            if let note = def?.note, !note.isEmpty {
                Text(note).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
            }
            PieceActions(item: item, desk: desk).environment(\.popupClose, { onDone() })
        }
    }

    @ViewBuilder private func footer(_ card: CardDef?) -> some View {
        if mode == .info {
            useButtons(card)
            if !item.isBound {
                Button { MBHaptics.play(.tick); mode = .gift; Task { await loadFriends() } } label: { Text("Gift to a friend").frame(maxWidth: .infinity) }
                    .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                    .accessibilityIdentifier("artifact-gift")
            }
        } else {
            Button { mode = .info; problem = nil } label: { Text("Back").frame(maxWidth: .infinity) }
                .buttonStyle(MBSecondaryButtonStyle(size: .regular))
        }
    }

    @ViewBuilder private func useButtons(_ card: CardDef?) -> some View {
        if let card, card.kind == .profile {
            let on: Bool = season.pass.equipped[SeasonPass.profileCardKey] == item.id
            if on {
                MBStatusPill(text: "On your card", state: .ok)
            } else {
                Button { equipProfileCard() } label: { Text("Use on your card").frame(maxWidth: .infinity) }
                    .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                    .accessibilityIdentifier("artifact-set-active")
            }
        } else if let card, card.kind == .company {
            Button { MBHaptics.play(.tick); mode = .company } label: { Text("Use for a company").frame(maxWidth: .infinity) }
                .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                .accessibilityIdentifier("artifact-use-company")
        } else {
            let at: Int? = local.showcase.firstIndex(of: item.id)
            Button { toggleShowcase() } label: { Text(at == nil ? "Pin to your shelf" : "Unpin from your shelf").frame(maxWidth: .infinity) }
                .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                .accessibilityIdentifier("artifact-showcase")
        }
    }

    private func equipProfileCard() {
        _ = season.equipProfileCard(item.id)
        if season.pass.equipped[SeasonPass.profileCardKey] == item.id { MBHaptics.play(.press) }
    }

    private func toggleShowcase() {
        var list: [String] = local.showcase
        if let i = list.firstIndex(of: item.id) { list.remove(at: i); problem = nil }
        else if list.count < ProfileLocal.showcaseSlots { list.append(item.id); problem = nil }
        else {
            MBHaptics.play(.refuse)
            problemTone = MB.caution
            problem = "Your shelf pins \(ProfileLocal.showcaseSlots) pieces. Unpin one first."
            return
        }
        MBHaptics.play(.select)
        local.setShowcase(list)
    }

    private var giftList: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            if let friendsFailure { MBEmptyState.error(title: friendsFailure, retry: { Task { await loadFriends() } }) }
            Text(friends.isEmpty ? "You have no friends to send it to yet." : "Pick a friend. It leaves your storage.").mbText(.caption, color: MB.inkSoft)
            ForEach(friends) { (f: PlayerProfile) in
                Button {
                    Task {
                        if await GiftSender.send(item, to: f, online: online) { onDone() }
                    }
                } label: {
                    MBRow(title: f.displayName, leading: { MBPortrait(face: nil, name: f.displayName, mood: nil, size: .s, label: f.displayName, ring: .none) }, trailing: { EmptyView() })
                }
                .buttonStyle(MBPressStyle())
            }
        }
    }

    private var companyList: some View {
        let list: [Company] = store.engine?.state.companies.filter { (c: Company) -> Bool in c.status.isLive } ?? []
        return VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("Which company wears it?").mbText(.caption, color: MB.inkSoft)
            ForEach(list) { (c: Company) in
                Button {
                    let cabinet: Cabinet = session.state.cabinet
                    let id: String = item.id
                    _ = store.act { (e: inout GameEngine) -> Void in _ = e.applyCompanyCard(itemID: id, companyID: c.id, cabinet: cabinet) }
                    MBHaptics.play(.outcomeGood)
                    onDone()
                } label: {
                    MBRow(title: c.name, leading: { EmptyView() }, trailing: { EmptyView() })
                }
                .buttonStyle(MBPressStyle())
            }
        }
    }

    private func loadFriends() async {
        guard online.isSignedIn else { friends = []; return }
        do {
            friends = try await online.service.friends().friends
            friendsFailure = nil
        } catch {
            friendsFailure = OnlineWords.friendly(error)
        }
    }
}
