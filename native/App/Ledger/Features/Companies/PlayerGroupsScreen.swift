import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

/// The one entry to player groups: search and browse, start your own, and see the ones you belong to.
struct PlayerGroupsScreen: View {
    @EnvironmentObject var store: GameStore
    @Environment(OnlineSession.self) private var online
    @ObservedObject private var hub: AssociationStore = AssociationStore.shared
    @State private var query: String = ""
    @State private var creating: Bool = false

    var body: some View {
        PhonePageScroll(spacing: Theme.Space.l) {
            if let e = store.engine { content(e) }
        }
        .appScreen(title: "Player groups", subtitle: "Join one or start your own")
        .navigationDestination(isPresented: $creating) { PlayerGroupEditor(existing: nil) }
        .task(id: query) {
            await hub.attachBackend(online.service)
            // A typed search waits for a pause before asking the server.
            if !query.isEmpty { try? await Task.sleep(nanoseconds: 400_000_000) }
            guard !Task.isCancelled else { return }
            await hub.refresh(query: query)
        }
        .refreshable { await hub.refresh(query: query) }
    }

    @ViewBuilder private func content(_ e: GameEngine) -> some View {
        let mine: [AssociationClub] = hub.myGroups(e).filter { (c: AssociationClub) -> Bool in hub.matches(c, query) }
        let found: [AssociationClub] = hub.everyGroup(e).filter { (c: AssociationClub) -> Bool in
            hub.matches(c, query) && !hub.myGroups(e).contains { (m: AssociationClub) -> Bool in m.id == c.id }
        }
        searchGroup
        Button { creating = true } label: { Text("Create a player group") }
            .buttonStyle(PrimaryButtonStyle(fullWidth: true)).accessibilityIdentifier("groups-create")
            .disabled(hub.service.status == .signedOut)
        serverNotice
        if !mine.isEmpty {
            OnlineGroup(title: "My groups") { rows(mine, e) }
        }
        OnlineGroup(title: "Find a group", footer: "A company belongs to one group at a time. The group's leader sets who may join and what members commit to.") {
            if found.isEmpty {
                Text(emptyWords).textStyle(.body, tint: Theme.inkSoft).frame(minHeight: 48, alignment: .leading).fixedSize(horizontal: false, vertical: true)
            } else {
                rows(found, e)
            }
        }
    }

    /// What the server said about loading: a spinner the first time, a retry when it failed, a sign-in note for a guest.
    @ViewBuilder private var serverNotice: some View {
        switch hub.service.status {
        case .ready: EmptyView()
        case .loading:
            if hub.service.isLive && hub.service.groups().isEmpty {
                HStack(spacing: Theme.Space.s) {
                    ProgressView().tint(Theme.inkSoft)
                    Text("Loading groups of real players").textStyle(.caption, tint: Theme.inkSoft)
                }
                .accessibilityIdentifier("groups-loading")
            }
        case .signedOut:
            Text("Sign in to find, join and lead groups with real players.").textStyle(.body, tint: Theme.inkSoft).fixedSize(horizontal: false, vertical: true)
        case .failed(let why):
            VStack(alignment: .leading, spacing: Theme.Space.s) {
                InlineMessage(text: why)
                Button { Task { await hub.refresh(query: query) } } label: { Text("Try again") }
                    .buttonStyle(SecondaryButtonStyle(size: .compact)).accessibilityIdentifier("groups-retry")
            }
        }
    }

    private var emptyWords: String {
        switch hub.service.status {
        case .loading where hub.service.isLive: return "Looking for groups."
        case .failed, .signedOut: return "Groups of players are not shown right now."
        default: return query.isEmpty && hub.service.isLive ? "No player has started a group yet. Start the first one." : "No group matches."
        }
    }

    private var searchGroup: some View {
        OnlineGroup(title: "") {
            HStack(spacing: Theme.Space.s) {
                LedgerGlyph(glyph: Glyph.search, size: Theme.Icon.small, tint: Theme.inkFaint)
                TextField("Search by name, trade or leader", text: $query)
                    .textFieldStyle(.plain).textStyle(.headline, weight: .regular)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                    .accessibilityIdentifier("groups-search")
            }
            .frame(minHeight: 48)
        }
    }

    private func rows(_ list: [AssociationClub], _ e: GameEngine) -> some View {
        ForEach(Array(list.enumerated()), id: \.element.id) { (i: Int, c: AssociationClub) in
            if i > 0 { Hairline() }
            NavigationLink { PlayerGroupPage(club: c) } label: {
                LedgerRow(leading: .glyph(Glyph.people), title: c.name, subtitle: subtitle(c), pill: c.needsApproval == true ? "Ask to join" : "Open", chevron: true)
            }
            .buttonStyle(PressableStyle())
            .accessibilityIdentifier("groups-row-\(c.id)")
        }
    }

    private func subtitle(_ c: AssociationClub) -> String {
        let n: Int = hub.pooledMembers(of: c, includingYou: false)
        // A founding group's real membership is read from the server when its page opens, so no count is claimed before then.
        if hub.service.isLive, c.ownerID == nil, n == 0 { return "Founding group" }
        return [c.ownerName.map { "Led by \($0)" } ?? "Founding group", "\(n) \(n == 1 ? "member" : "members")"].joined(separator: " · ")
    }
}

/// Create a player group or change the rules of one you lead.
struct PlayerGroupEditor: View {
    @EnvironmentObject var store: GameStore
    @Environment(\.dismiss) private var dismiss
    @Environment(OnlineSession.self) private var online
    var existing: AssociationClub?
    @State private var name: String
    @State private var trade: String
    @State private var region: String
    @State private var minLevel: Int
    @State private var approval: Bool
    @State private var dues: Int
    @State private var standards: Set<AssociationStandard>
    @State private var commitment: String
    @State private var problem: String?
    @State private var saving: Bool = false

    init(existing: AssociationClub?) {
        self.existing = existing
        _name = State(initialValue: existing?.name ?? "")
        _trade = State(initialValue: existing?.tradeName ?? "")
        _region = State(initialValue: existing?.region ?? "")
        _minLevel = State(initialValue: existing?.minLevel ?? 0)
        _approval = State(initialValue: existing?.needsApproval ?? false)
        _dues = State(initialValue: Int(existing?.monthlyFee ?? 0))
        _standards = State(initialValue: Set(existing?.standards ?? []))
        _commitment = State(initialValue: existing?.commitment ?? "")
    }

    var body: some View {
        PhonePageScroll(spacing: Theme.Space.l) {
            if let e = store.engine { form(e) }
        }
        .appScreen(title: existing == nil ? "New player group" : "Group rules", subtitle: existing?.name ?? "You lead it and set its rules")
    }

    @ViewBuilder private func form(_ e: GameEngine) -> some View {
        let live: [Company] = e.state.companies.filter { (c: Company) -> Bool in c.status.isLive }
        let trades: [String] = Array(Set(live.map { (c: Company) -> String in e.tradeName(c) } + (trade.isEmpty ? [] : [trade]))).sorted()
        let regions: [String] = Array(Set(live.map { (c: Company) -> String in c.countryCode } + (region.isEmpty ? [] : [region]))).sorted()
        OnlineGroup(title: "Name") {
            TextField("Group name", text: $name)
                .textFieldStyle(.plain).textStyle(.headline, weight: .regular).frame(minHeight: 48)
                .accessibilityIdentifier("group-edit-name")
        }
        OnlineGroup(title: "Who can join", footer: "Anyone who meets these can join, or apply if you accept members yourself.") {
            Toggle(isOn: $approval) { Text("I accept each member").textStyle(.body) }.frame(minHeight: 48)
                .accessibilityIdentifier("group-edit-approval")
            Hairline()
            HStack {
                Text("Trade").textStyle(.body)
                Spacer()
                Picker("Trade", selection: $trade) {
                    Text("Any trade").tag("")
                    ForEach(trades, id: \.self) { (t: String) in Text(t).tag(t) }
                }.labelsHidden()
            }
            .frame(minHeight: 48)
            Hairline()
            HStack {
                Text("Country").textStyle(.body)
                Spacer()
                Picker("Country", selection: $region) {
                    Text("Any country").tag("")
                    ForEach(regions, id: \.self) { (r: String) in Text(OnlineCountry.name(r)).tag(r) }
                }.labelsHidden()
            }
            .frame(minHeight: 48)
            Hairline()
            Stepper(value: $minLevel, in: 0...GroupRules.maxLevel) {
                Text(minLevel == 0 ? "No level needed" : "Player level \(minLevel) or higher").textStyle(.body)
            }
            .frame(minHeight: 48)
        }
        OnlineGroup(title: "Dues", footer: "Charged to each member company every fourth week. Members also share group buying.") {
            Stepper(value: $dues, in: 0...Int(GroupRules.maxDues), step: 5) {
                Text(dues == 0 ? "No dues" : "\(dues) a month").textStyle(.body, numeric: true)
            }
            .frame(minHeight: 48)
        }
        OnlineGroup(title: "What members commit to", footer: "Members are checked every fourth week. A miss brings a warning, then a fine, then removal.") {
            ForEach(Array(AssociationStandard.allCases.enumerated()), id: \.element) { (i: Int, s: AssociationStandard) in
                if i > 0 { Hairline() }
                Toggle(isOn: Binding(get: { standards.contains(s) }, set: { on in if on { standards.insert(s) } else { standards.remove(s) } })) {
                    Text(s.rule).textStyle(.body).fixedSize(horizontal: false, vertical: true)
                }
                .padding(.vertical, Theme.Space.xs).frame(minHeight: 48)
            }
            Hairline()
            TextField("In your own words (optional)", text: $commitment, axis: .vertical)
                .textFieldStyle(.plain).textStyle(.body).lineLimit(2...4).padding(.vertical, Theme.Space.s)
                .accessibilityIdentifier("group-edit-commitment")
        }
        if let p = problem { InlineMessage(text: p) }
        if existing != nil {
            Text("Changes apply to companies that join after you save.").textStyle(.caption, tint: Theme.inkFaint)
        }
        Button { save() } label: { Text(saving ? "Saving" : existing == nil ? "Create group" : "Save rules") }
            .buttonStyle(PrimaryButtonStyle(fullWidth: true)).accessibilityIdentifier("group-edit-save")
            .disabled(saving)
    }

    private func save() {
        guard !saving else { return }
        let hub: AssociationStore = AssociationStore.shared
        let id: String = existing?.id ?? "pg." + String(UUID().uuidString.prefix(8)).lowercased()
        let club: AssociationClub? = GroupRules.create(
            id: id, ownerID: existing?.ownerID ?? hub.service.meID, ownerName: existing?.ownerName ?? online.profile?.displayName ?? "You",
            name: name, tradeName: trade.isEmpty ? nil : trade, region: region.isEmpty ? nil : region, dues: Double(dues),
            standards: Array(standards), minLevel: minLevel, needsApproval: approval, commitment: commitment)
        guard let club else {
            problem = "Give the group a name of \(GroupRules.minName) to \(GroupRules.maxName) letters."
            return
        }
        problem = nil
        saving = true
        let isNew: Bool = existing == nil
        Task { @MainActor in
            do {
                if isNew { _ = try await hub.service.createGroup(club) } else { _ = try await hub.service.updateGroup(club) }
                await hub.refresh()
                dismiss()
            } catch {
                problem = AssociationWireText.text(error)
                saving = false
            }
        }
    }
}
