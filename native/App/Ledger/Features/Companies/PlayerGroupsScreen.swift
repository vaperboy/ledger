import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

/// The one entry to player groups: search and browse, start your own, and see the ones you belong to.
struct PlayerGroupsScreen: View {
    @EnvironmentObject var store: GameStore
    @ObservedObject private var hub: AssociationStore = AssociationStore.shared
    @State private var query: String = ""
    @State private var creating: Bool = false

    var body: some View {
        PhonePageScroll(spacing: Theme.Space.l) {
            if let e = store.engine { content(e) }
        }
        .appScreen(title: "Player groups", subtitle: "Join one or start your own")
        .navigationDestination(isPresented: $creating) { PlayerGroupEditor(existing: nil) }
    }

    @ViewBuilder private func content(_ e: GameEngine) -> some View {
        let mine: [AssociationClub] = hub.myGroups(e).filter { (c: AssociationClub) -> Bool in hub.matches(c, query) }
        let found: [AssociationClub] = hub.everyGroup(e).filter { (c: AssociationClub) -> Bool in
            hub.matches(c, query) && !hub.myGroups(e).contains { (m: AssociationClub) -> Bool in m.id == c.id }
        }
        searchGroup
        Button { creating = true } label: { Text("Create a player group") }
            .buttonStyle(PrimaryButtonStyle(fullWidth: true)).accessibilityIdentifier("groups-create")
        if !mine.isEmpty {
            OnlineGroup(title: "My groups") { rows(mine, e) }
        }
        OnlineGroup(title: "Find a group", footer: "A company belongs to one group at a time. The group's leader sets who may join and what members commit to.") {
            if found.isEmpty {
                Text("No group matches.").textStyle(.body, tint: Theme.inkSoft).frame(minHeight: 48, alignment: .leading)
            } else {
                rows(found, e)
            }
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
        Button { save() } label: { Text(existing == nil ? "Create group" : "Save rules") }
            .buttonStyle(PrimaryButtonStyle(fullWidth: true)).accessibilityIdentifier("group-edit-save")
    }

    private func save() {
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
        hub.service.save(club)
        hub.changed()
        dismiss()
    }
}
