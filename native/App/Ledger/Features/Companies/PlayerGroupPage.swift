import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

/// One player group. Everyone sees its rules and members; the leader also reads applications, and everyone else joins or applies in the Join tab.
struct PlayerGroupPage: View {
    enum Tab: String, Hashable { case rules = "Rules", members = "Members", join = "Join", applications = "Applications" }

    @EnvironmentObject var store: GameStore
    @Environment(OnlineSession.self) private var online
    @ObservedObject private var hub: AssociationStore = AssociationStore.shared
    var club: AssociationClub
    @State private var tab: Tab = .rules
    @State private var consequence: AssociationChoice?
    @State private var problem: String?
    @State private var editing: Bool = false
    @State private var notes: [Int: String] = [:]
    @State private var busy: Set<String> = []

    private var current: AssociationClub { hub.service.groups().first { (c: AssociationClub) -> Bool in c.id == club.id } ?? club }

    var body: some View {
        let c: AssociationClub = current
        let leader: Bool = hub.isLeader(c)
        let pending: Int = hub.service.applications(for: c).count
        VStack(spacing: 0) {
            GroupSectionBar(tab: $tab, badges: [Tab.applications: pending], sections: leader ? [.rules, .members, .applications, .join] : [.rules, .members, .join], idPrefix: "pg-tab-")
                .padding(.top, Theme.Space.s)
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Space.l) {
                    if let p = problem { InlineMessage(text: p) }
                    if let e = store.engine { content(e, c, leader) }
                }
                .padding(.horizontal, Theme.Space.page).padding(.top, Theme.Space.m).padding(.bottom, Theme.Space.l)
                .frame(maxWidth: 760).frame(maxWidth: .infinity)
            }
            .scrollIndicators(.hidden)
            .refreshable { await reload() }
        }
        .task(id: tab) { await reload() }
        .appScreen(title: c.name, subtitle: c.ownerName.map { "Led by \($0)" } ?? "Founding group")
        .centerSheet(item: $consequence, category: .medium, tone: .info) { (ch: AssociationChoice) in
            AssociationConsequencePopup(choice: ch) { (why: String?) in
                consequence = nil
                problem = why
                hub.changed()
                Task { await reload() }
            }.environmentObject(store)
        }
        .navigationDestination(isPresented: $editing) { PlayerGroupEditor(existing: c) }
    }

    /// Reads this group's members and applications, and the answers to this player's own applications, from the server.
    private func reload() async {
        await hub.attachBackend(online.service)
        await hub.refresh()
        await hub.refreshDetail(of: club)
    }

    /// A spinner while the server answers, a retry when it did not; nil once the lists can be shown.
    @ViewBuilder private func serverState(_ c: AssociationClub) -> some View {
        switch hub.service.detailStatus(of: c) {
        case .failed(let why):
            VStack(alignment: .leading, spacing: Theme.Space.s) {
                InlineMessage(text: why)
                Button { Task { await reload() } } label: { Text("Try again") }
                    .buttonStyle(SecondaryButtonStyle(size: .compact)).accessibilityIdentifier("pg-retry")
            }
        case .signedOut: Text("Sign in to see the members.").textStyle(.body, tint: Theme.inkSoft)
        case .loading:
            HStack(spacing: Theme.Space.s) {
                ProgressView().tint(Theme.inkSoft)
                Text("Loading").textStyle(.caption, tint: Theme.inkSoft)
            }
            .accessibilityIdentifier("pg-loading")
        case .ready: EmptyView()
        }
    }

    @ViewBuilder private func content(_ e: GameEngine, _ c: AssociationClub, _ leader: Bool) -> some View {
        switch tab {
        case .rules: rules(e, c, leader)
        case .members: members(e, c)
        case .join: join(e, c, leader)
        case .applications: applications(c)
        }
    }

    // MARK: Rules

    private func rules(_ e: GameEngine, _ c: AssociationClub, _ leader: Bool) -> some View {
        let n: Int = hub.pooledMembers(of: c, includingYou: false)
        return VStack(alignment: .leading, spacing: Theme.Space.l) {
            card("Who can join") {
                Text(GroupRules.joinWords(c)).textStyle(.body).fixedSize(horizontal: false, vertical: true)
                ForEach(GroupRules.entryLines(c), id: \.self) { (l: String) in Text("· " + l).textStyle(.body).fixedSize(horizontal: false, vertical: true) }
            }
            card("Dues") { Text(GroupRules.duesWords(c) + (c.monthlyFee > 0 ? " Taken when a company joins, then every fourth week." : "")).textStyle(.body).fixedSize(horizontal: false, vertical: true) }
            card("What members commit to") {
                if let note = c.commitment { Text(note).textStyle(.body).fixedSize(horizontal: false, vertical: true) }
                ForEach(c.standards, id: \.self) { (s: AssociationStandard) in Text("· " + s.rule).textStyle(.body).fixedSize(horizontal: false, vertical: true) }
                if c.commitment == nil && c.standards.isEmpty { Text("Nothing beyond paying the dues.").textStyle(.body) }
                if !c.standards.isEmpty {
                    Text("Checked every fourth week. A miss brings a warning, then a fine of one more month of dues, then removal.")
                        .textStyle(.caption, tint: Theme.inkFaint).fixedSize(horizontal: false, vertical: true)
                }
            }
            card("Group buying") {
                Text(GroupPurchasing.words(members: n + 1, rate: GroupPurchasing.rate(members: n + 1, cap: c.discountCap), cap: c.discountCap)).textStyle(.body).fixedSize(horizontal: false, vertical: true)
                Text("The discount applies to catalogue supply lines and never goes above \(Int(saturating: (c.discountCap * 100).rounded())) percent in this group.")
                    .textStyle(.caption, tint: Theme.inkFaint).fixedSize(horizontal: false, vertical: true)
            }
            if leader {
                Button { editing = true } label: { Text("Change the rules") }
                    .buttonStyle(SecondaryButtonStyle(fullWidth: true)).accessibilityIdentifier("pg-edit")
            }
        }
    }

    private func card<Inner: View>(_ title: String, @ViewBuilder _ build: () -> Inner) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            Text(title).capsLabel(Theme.ivoryFaint)
            build()
        }
        .padding(Theme.Space.m).frame(maxWidth: .infinity, alignment: .leading).glassSurface()
    }

    // MARK: Members

    @ViewBuilder private func members(_ e: GameEngine, _ c: AssociationClub) -> some View {
        let rows: [AssociationMemberRow] = hub.service.members(of: c)
        let mine: [Company] = e.state.companies.filter { (co: Company) -> Bool in TradeAssociations.membership(e.state, companyID: co.id)?.club.id == c.id }
        let state: AssociationStatus = hub.service.detailStatus(of: c)
        if hub.service.isLive && state != .ready && rows.isEmpty { serverState(c).padding(.vertical, Theme.Space.s) }
        if !hub.service.isLive || state == .ready || !rows.isEmpty || !mine.isEmpty { memberList(c, rows, mine) }
    }

    private func memberList(_ c: AssociationClub, _ rows: [AssociationMemberRow], _ mine: [Company]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if rows.isEmpty && mine.isEmpty { Text("No members yet.").textStyle(.body, tint: Theme.inkSoft).padding(.vertical, Theme.Space.m) }
            ForEach(Array(mine.enumerated()), id: \.element.id) { (i: Int, co: Company) in
                if i > 0 { Hairline() }
                LedgerRow(leading: .initials("You"), title: co.name, subtitle: "Your company")
            }
            ForEach(Array(rows.enumerated()), id: \.element.id) { (i: Int, r: AssociationMemberRow) in
                if i > 0 || !mine.isEmpty { Hairline() }
                NavigationLink { PlayerProfileView(playerID: r.id) } label: {
                    LedgerRow(leading: .initials(r.profile.initials), title: r.profile.displayName,
                              subtitle: [r.id == c.ownerID ? "Leader" : nil, r.line, r.profile.level.map { "Level \($0)" }, OnlineCountry.name(r.profile.countryCode)]
                                .compactMap { $0 }.joined(separator: " · "), chevron: true)
                }
                .buttonStyle(PressableStyle())
                .accessibilityIdentifier("pg-member-\(r.id)")
            }
        }
        .padding(.horizontal, Theme.Space.m).glassSurface()
    }

    // MARK: Applications (leader)

    @ViewBuilder private func applications(_ c: AssociationClub) -> some View {
        let list: [GroupApplication] = hub.service.applications(for: c)
        if c.needsApproval != true {
            Text("This group is open: anyone who meets the rules joins at once, so nothing waits for you. Turn on \"I accept each member\" in the rules to review applicants.")
                .textStyle(.body, tint: Theme.inkSoft).fixedSize(horizontal: false, vertical: true)
        } else if list.isEmpty && hub.service.isLive && hub.service.detailStatus(of: c) != .ready {
            serverState(c)
        } else if list.isEmpty {
            Text("No applications waiting.").textStyle(.body, tint: Theme.inkSoft)
        } else {
            ForEach(list) { (a: GroupApplication) in
                VStack(alignment: .leading, spacing: Theme.Space.s) {
                    Text(a.applicantName).textStyle(.title)
                    Text([a.level.map { "Level \($0)" }, OnlineCountry.name(a.countryCode), a.companyName.isEmpty ? nil : "applies with \(a.companyName)"]
                        .compactMap { $0 }.joined(separator: " · ")).textStyle(.caption, tint: Theme.inkSoft)
                    if !a.note.isEmpty { Text("\"" + a.note + "\"").textStyle(.body).fixedSize(horizontal: false, vertical: true) }
                    HStack(spacing: Theme.Space.s) {
                        Button { answer(a, accept: false) } label: { Text("Decline") }
                            .buttonStyle(SecondaryButtonStyle()).accessibilityIdentifier("pg-decline-\(a.id)").disabled(busy.contains(a.id))
                        Button { answer(a, accept: true) } label: { Text("Accept") }
                            .buttonStyle(PrimaryButtonStyle()).accessibilityIdentifier("pg-accept-\(a.id)").disabled(busy.contains(a.id))
                    }
                }
                .padding(Theme.Space.m).frame(maxWidth: .infinity, alignment: .leading).glassSurface()
            }
        }
    }

    private func answer(_ a: GroupApplication, accept: Bool) {
        guard busy.insert(a.id).inserted else { return }
        problem = nil
        Task { @MainActor in
            do {
                try await hub.service.answerApplication(a, accept: accept)
                hub.changed()
            } catch {
                problem = AssociationWireText.text(error)
            }
            busy.remove(a.id)
            await reload()
        }
    }

    // MARK: Join / apply

    @ViewBuilder private func join(_ e: GameEngine, _ c: AssociationClub, _ leader: Bool) -> some View {
        let open: [Company] = e.state.companies.filter { (co: Company) -> Bool in co.status == .open }
        if open.isEmpty {
            Text("Open a company first. Companies join groups, not players.").textStyle(.body, tint: Theme.inkSoft)
        } else {
            Text(c.needsApproval == true && !leader ? "The leader accepts each member. Apply with a company; once accepted, you join and the dues start." : "Pick the company that joins.")
                .textStyle(.caption, tint: Theme.inkSoft).fixedSize(horizontal: false, vertical: true)
            ForEach(open) { (co: Company) in companyCard(e, c, co, leader) }
        }
    }

    private func companyCard(_ e: GameEngine, _ c: AssociationClub, _ co: Company, _ leader: Bool) -> some View {
        let held: AssociationMembership? = TradeAssociations.membership(e.state, companyID: co.id)
        let unmet: [String] = GroupRules.unmet(c, level: e.playerLevel.level, tradeName: e.tradeName(co), region: co.countryCode)
        let app: GroupApplication? = hub.service.myApplication(to: c, companyKey: "\(co.id)")
        let id: Int = co.id
        return VStack(alignment: .leading, spacing: Theme.Space.s) {
            Text(co.name).textStyle(.title)
            if held?.club.id == c.id {
                Text("A member.").textStyle(.body, tint: Theme.gain)
                Button { consequence = AssociationChoice(club: c, companyID: id, join: false) } label: { Text("Leave the group") }
                    .buttonStyle(SecondaryButtonStyle(fullWidth: true)).accessibilityIdentifier("pg-leave-\(id)")
            } else if let other = held {
                Text("Belongs to \(other.club.name). Leave that group first.").textStyle(.body, tint: Theme.inkSoft).fixedSize(horizontal: false, vertical: true)
            } else if !unmet.isEmpty {
                ForEach(unmet, id: \.self) { (l: String) in Text(l).textStyle(.body, tint: Theme.loss).fixedSize(horizontal: false, vertical: true) }
            } else if c.needsApproval != true || leader || app?.status == .accepted {
                if app?.status == .accepted { Text("Accepted by the leader.").textStyle(.body, tint: Theme.gain) }
                Button { consequence = AssociationChoice(club: c, companyID: id, join: true) } label: { Text("Join") }
                    .buttonStyle(PrimaryButtonStyle(fullWidth: true)).accessibilityIdentifier("pg-join-\(id)")
            } else if app?.status == .pending {
                Text("Sent. Waiting for the leader to answer.").textStyle(.body, tint: Theme.inkSoft)
                Button { Task { await reload() } } label: { Text("Check for an answer") }
                    .buttonStyle(SecondaryButtonStyle(fullWidth: true)).accessibilityIdentifier("pg-check-\(id)")
            } else {
                if app?.status == .declined { Text("The leader declined this application. You can apply again.").textStyle(.body, tint: Theme.loss).fixedSize(horizontal: false, vertical: true) }
                TextField("Why do you want to join? (optional)", text: Binding(get: { notes[id] ?? "" }, set: { notes[id] = String($0.prefix(200)) }), axis: .vertical)
                    .textFieldStyle(.plain).textStyle(.body).lineLimit(1...3)
                    .accessibilityIdentifier("pg-note-\(id)")
                Button { send(e, c, co) } label: { Text(busy.contains("apply.\(id)") ? "Sending" : "Send application") }
                    .buttonStyle(PrimaryButtonStyle(fullWidth: true)).accessibilityIdentifier("pg-apply-\(id)").disabled(busy.contains("apply.\(id)"))
            }
        }
        .padding(Theme.Space.m).frame(maxWidth: .infinity, alignment: .leading).glassSurface()
    }

    private func send(_ e: GameEngine, _ c: AssociationClub, _ co: Company) {
        let key: String = "apply.\(co.id)"
        guard busy.insert(key).inserted else { return }
        problem = nil
        let who = GroupApplicant(name: online.profile?.displayName ?? "You", level: e.playerLevel.level, countryCode: co.countryCode,
                                 companyKey: "\(co.id)", companyName: co.name, note: notes[co.id] ?? "", tradeName: e.tradeName(co))
        let id: Int = co.id
        Task { @MainActor in
            do {
                _ = try await hub.service.sendApplication(to: c, as: who)
                notes[id] = nil
                hub.changed()
            } catch {
                problem = AssociationWireText.text(error)
            }
            busy.remove(key)
        }
    }
}
