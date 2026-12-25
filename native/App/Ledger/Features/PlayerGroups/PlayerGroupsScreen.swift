import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

struct GroupCrestWell: View {
    var tradeID: String?
    var size: CompanyCrest.Size = .s78
    var label: String

    var body: some View {
        if let tradeID, !tradeID.isEmpty {
            CompanyCrest(art: EmpireArt.trade(tradeID), size: size, label: label)
        } else {
            ZStack {
                Circle().fill(MB.portraitWell)
                MBIconView(.team, size: size.rawValue * 0.5, color: MB.brass)
                Circle().strokeBorder(MB.brass, lineWidth: MB.Stroke.rim)
            }
            .frame(width: size.rawValue, height: size.rawValue)
            .padding(MB.Space.xxs)
            .background(Circle().fill(MB.ground.opacity(0.8)))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(label)
        }
    }
}

extension GameEngine {
    func tradeIDsByName() -> [String: String] {
        Dictionary(data.catalog.trades.map { (pair: (key: String, value: Trade)) -> (String, String) in (pair.value.name, pair.key) }, uniquingKeysWith: { (a: String, _: String) -> String in a })
    }
}

struct PlayerGroupsScreen: View {
    @Environment(GameStore.self) var store
    @Environment(OnlineSession.self) private var online
    @ObservedObject private var hub: AssociationStore = AssociationStore.shared
    @State private var query: String = ""
    @State private var creating: Bool = false

    var body: some View {
        MBScroll {
            if let e = store.engine { content(e) }
        }
        .mbScreen(title: "Player groups", showsBack: true)
        .navigationDestination(isPresented: $creating) { PlayerGroupEditor(existing: nil) }
        .task(id: query) {
            await hub.attachBackend(online.service)
            if !query.isEmpty { try? await Task.sleep(nanoseconds: 400_000_000) }
            guard !Task.isCancelled else { return }
            await hub.refresh(query: query)
        }
        .refreshable { await hub.refresh(query: query) }
    }

    @ViewBuilder private func content(_ e: GameEngine) -> some View {
        let all: [AssociationClub] = hub.myGroups(e)
        let owned: Set<String> = Set(all.map { (c: AssociationClub) -> String in c.id })
        let mine: [AssociationClub] = all.filter { (c: AssociationClub) -> Bool in hub.matches(c, query) }
        let found: [AssociationClub] = hub.everyGroup(e).filter { (c: AssociationClub) -> Bool in hub.matches(c, query) && !owned.contains(c.id) }
        let trades: [String: String] = e.tradeIDsByName()
        MBField(text: $query, placeholder: "Search by name, trade or leader")
            .accessibilityIdentifier("groups-search")
        Button { creating = true } label: { Text("Create a player group").frame(maxWidth: .infinity) }
            .buttonStyle(MBPrimaryButtonStyle(size: .regular))
            .accessibilityIdentifier("groups-create")
            .disabled(hub.service.status == .signedOut)
        serverNotice
        if !mine.isEmpty {
            groupCard("My groups", mine, trades)
        }
        if found.isEmpty {
            if hub.service.status == .ready || hub.service.status == .loading && !hub.service.isLive {
                MBEmptyState.nothingFound(title: emptyWords)
            }
        } else {
            groupCard("Find a group", found, trades)
            Text("A company belongs to one group at a time. The group's leader sets who may join and what members commit to.")
                .mbText(.caption, color: MB.inkFaint)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder private var serverNotice: some View {
        switch hub.service.status {
        case .ready: EmptyView()
        case .loading:
            if hub.service.isLive && hub.service.groups().isEmpty {
                VStack(spacing: MB.Space.m) {
                    ForEach(0..<3, id: \.self) { _ in MBSkeletonCard(kind: .fit) }
                }
                .accessibilityIdentifier("groups-loading")
            }
        case .signedOut:
            MBEmptyState.nothingYet(title: "Sign in to find, join and lead groups with real players.")
        case .failed(let why):
            MBEmptyState.error(title: why, retry: { Task { await hub.refresh(query: query) } })
        }
    }

    private var emptyWords: String {
        query.isEmpty && hub.service.isLive ? "No player has started a group yet. Start the first one." : "No group matches."
    }

    private func groupCard(_ title: String, _ list: [AssociationClub], _ trades: [String: String]) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text(title).mbText(.cardTitle)
            MBRowStack {
                ForEach(list) { (c: AssociationClub) in
                    NavigationLink { PlayerGroupPage(club: c) } label: {
                        MBRow(title: c.name, subtitle: subtitle(c), chevron: true,
                              leading: { GroupCrestWell(tradeID: c.tradeName.flatMap { trades[$0] }, size: .s44, label: c.name) },
                              trailing: { MBStatusPill(text: c.needsApproval == true ? "Ask to join" : "Open", state: c.needsApproval == true ? .tight : .ok) })
                    }
                    .buttonStyle(MBPressStyle())
                    .accessibilityIdentifier("groups-row-\(c.id)")
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard(lift: .flat)
    }

    private func subtitle(_ c: AssociationClub) -> String {
        let n: Int = hub.pooledMembers(of: c, includingYou: false)
        if hub.service.isLive, c.ownerID == nil, n == 0 { return "Founding group" }
        return [c.ownerName.map { "Led by \($0)" } ?? "Founding group", "\(n) \(n == 1 ? "member" : "members")"].joined(separator: " · ")
    }
}

struct PlayerGroupEditor: View {
    private enum Pick: String, Identifiable {
        case trade, country
        var id: String { rawValue }
    }

    @Environment(GameStore.self) var store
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
    @State private var picking: Pick?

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
        MBScroll {
            if let e = store.engine { form(e) }
        }
        .mbScreen(title: existing == nil ? "New player group" : "Group rules", subtitle: existing?.name ?? "")
    }

    @ViewBuilder private func form(_ e: GameEngine) -> some View {
        let live: [Company] = e.state.companies.filter { (c: Company) -> Bool in c.status.isLive }
        let trades: [String] = Array(Set(live.map { (c: Company) -> String in e.tradeName(c) } + (trade.isEmpty ? [] : [trade]))).sorted()
        let regions: [String] = Array(Set(live.map { (c: Company) -> String in c.countryCode } + (region.isEmpty ? [] : [region]))).sorted()
        let tradeID: String? = trade.isEmpty ? nil : e.tradeIDsByName()[trade]
        VStack(spacing: MB.Space.s) {
            GroupCrestWell(tradeID: tradeID, size: .s78, label: name.isEmpty ? "Group crest" : name)
            Text(name.isEmpty ? "Your group" : name)
                .mbText(.cardTitle, color: name.isEmpty ? MB.inkFaint : MB.ink)
                .id(name)
                .transition(.opacity)
                .animation(MBMotion.fade, value: name)
            Text(dues == 0 ? "No dues" : "Dues \(e.homeCurrency.amount(Double(dues))) a month")
                .mbText(.caption, color: MB.inkSoft)
                .monospacedDigit()
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
        MBField(text: $name, placeholder: "Group name")
            .accessibilityIdentifier("group-edit-name")
        section("Who can join", footer: "Anyone who meets these can join, or apply if you accept members yourself.") {
            switchRow("I accept each member", isOn: $approval, id: "group-edit-approval")
            MBRow(title: "Trade", chevron: true, trailing: { Text(trade.isEmpty ? "Any trade" : trade).mbText(.body, color: MB.inkSoft) })
                .onTapGesture { picking = .trade }
                .accessibilityAddTraits(.isButton)
            MBRow(title: "Country", chevron: true, trailing: { Text(region.isEmpty ? "Any country" : OnlineCountry.name(region)).mbText(.body, color: MB.inkSoft) })
                .onTapGesture { picking = .country }
                .accessibilityAddTraits(.isButton)
            MBRow(title: minLevel == 0 ? "No level needed" : "Player level \(minLevel) or higher",
                  trailing: { MBStepper(value: Binding(get: { Double(minLevel) }, set: { minLevel = Int($0) }), range: 0...Double(GroupRules.maxLevel), step: 1, label: "Minimum level") })
        }
        section("Dues", footer: "Charged to each member company every fourth week. Members also share group buying.") {
            MBRow(title: dues == 0 ? "No dues" : "\(dues) a month",
                  trailing: { MBStepper(value: Binding(get: { Double(dues) }, set: { dues = Int($0) }), range: 0...GroupRules.maxDues, step: 5, label: "Dues") })
        }
        section("What members commit to", footer: "Members are checked every fourth week. A miss brings a warning, then a fine, then removal.") {
            ForEach(Array(AssociationStandard.allCases.enumerated()), id: \.element) { (i: Int, s: AssociationStandard) in
                switchRow(s.rule, isOn: Binding(get: { standards.contains(s) }, set: { on in if on { standards.insert(s) } else { standards.remove(s) } }), id: "group-edit-standard-\(i)")
            }
            MBField(text: $commitment, placeholder: "In your own words (optional)", lines: 2...4, limit: GroupRules.maxCommitment)
                .accessibilityIdentifier("group-edit-commitment")
        }
        if let p = problem { Text(p).mbText(.caption, color: MB.loss).fixedSize(horizontal: false, vertical: true) }
        if existing != nil {
            Text("Changes apply to companies that join after you save.").mbText(.caption, color: MB.inkFaint)
        }
        Button { save() } label: { Text(existing == nil ? "Create group" : "Save rules").frame(maxWidth: .infinity) }
            .buttonStyle(MBPrimaryButtonStyle(size: .large))
            .environment(\.mbButtonLoading, saving)
            .disabled(saving)
            .accessibilityIdentifier("group-edit-save")
            .mbSheet(item: $picking, title: { _ in "" }, detent: .page) { (p: Pick) in picker(p, trades: trades, regions: regions) }
    }

    private func section<Inner: View>(_ title: String, footer: String, @ViewBuilder _ inner: () -> Inner) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text(title).mbText(.cardTitle)
            MBRowStack { inner() }
            Text(footer).mbText(.caption, color: MB.inkFaint).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard(lift: .flat)
    }

    private func switchRow(_ title: String, isOn: Binding<Bool>, id: String) -> some View {
        MBRow(title: title, trailing: { MBSwitch(isOn: isOn, label: title) })
            .accessibilityIdentifier(id)
    }

    @ViewBuilder private func picker(_ p: Pick, trades: [String], regions: [String]) -> some View {
        let anyTitle: String = p == .trade ? "Any trade" : "Any country"
        let current: String = p == .trade ? trade : region
        let options: [String] = p == .trade ? trades : regions
        VStack(alignment: .leading, spacing: 0) {
            Text(p == .trade ? "Trade" : "Country").mbText(.cardTitle).padding(.bottom, MB.Space.s)
            MBRowStack {
                pickRow(anyTitle, selected: current.isEmpty) { set(p, "") }
                ForEach(options, id: \.self) { (o: String) in
                    pickRow(p == .trade ? o : OnlineCountry.name(o), selected: current == o) { set(p, o) }
                }
            }
        }
    }

    private func pickRow(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button { MBHaptics.play(.select); action() } label: {
            MBRow(title: title, trailing: { if selected { MBIconView(.check, size: 16, color: MB.brass) } })
        }
        .buttonStyle(MBPressStyle())
    }

    private func set(_ p: Pick, _ value: String) {
        if p == .trade { trade = value } else { region = value }
        picking = nil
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
            MBHaptics.play(.refuse)
            return
        }
        if NameFilter.isBlocked(commitment) {
            problem = "Those words are not allowed. Change them and try again."
            MBHaptics.play(.refuse)
            return
        }
        problem = nil
        saving = true
        let isNew: Bool = existing == nil
        Task { @MainActor in
            do {
                if isNew { _ = try await hub.service.createGroup(club) } else { _ = try await hub.service.updateGroup(club) }
                await hub.refresh()
                MBHaptics.play(.stamp)
                store.show("Saved.", tone: "good")
                dismiss()
            } catch {
                problem = AssociationWireText.text(error)
                saving = false
                MBHaptics.play(.refuse)
            }
        }
    }
}
