import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

struct PlayerGroupPage: View {
    enum Tab: String, Hashable { case rules = "Rules", members = "Members", join = "Join", applications = "Applications" }

    @Environment(GameStore.self) var store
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
        let tabs: [Tab] = leader ? [.rules, .members, .applications, .join] : [.rules, .members, .join]
        VStack(spacing: 0) {
            MBSegmented(selection: $tab, items: tabs, title: { $0.rawValue }, style: .tabs, label: "Group", badges: [.applications: pending])
                .padding(.horizontal, MB.Space.page).padding(.bottom, MB.Space.s)
            SegmentPager(items: tabs, selection: $tab) { (t: Tab) in
                MBScroll {
                    if let p = problem { Text(p).mbText(.caption, color: MB.loss).fixedSize(horizontal: false, vertical: true) }
                    if let e = store.engine { content(t, e, c, leader) }
                }
                .refreshable { await reload() }
            }
        }
        .task { await reload() }
        .mbScreen(title: c.name, subtitle: c.ownerName.map { "Led by \($0)" } ?? "Founding group")
        .mbSheet(item: $consequence, title: { _ in "" }) { (ch: AssociationChoice) in
            AssociationConsequencePopup(choice: ch) { (why: String?) in
                consequence = nil
                problem = why
                hub.changed()
                Task { await reload() }
            }.environment(store)
        }
        .navigationDestination(isPresented: $editing) { PlayerGroupEditor(existing: c) }
    }

    private func reload() async {
        await hub.attachBackend(online.service)
        await hub.refresh()
        await hub.refreshDetail(of: club)
    }

    @ViewBuilder private func serverState(_ c: AssociationClub) -> some View {
        switch hub.service.detailStatus(of: c) {
        case .failed(let why):
            MBEmptyState(kind: .error, drawing: .error, title: why, actionTitle: "Try again", action: { Task { await reload() } })
        case .signedOut:
            MBEmptyState(drawing: .nothingYet, title: "Sign in to see the members.")
        case .loading:
            MBSkeletonCard(kind: .row).accessibilityIdentifier("pg-loading")
        case .ready: EmptyView()
        }
    }

    @ViewBuilder private func content(_ t: Tab, _ e: GameEngine, _ c: AssociationClub, _ leader: Bool) -> some View {
        switch t {
        case .rules: rules(c, leader)
        case .members: members(e, c)
        case .join: join(e, c, leader)
        case .applications: applications(c)
        }
    }

    private func card<Inner: View>(_ title: String, @ViewBuilder _ build: () -> Inner) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text(title).mbText(.overline, color: MB.inkSoft)
            build()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard(lift: .flat)
    }

    private func line(_ text: String, color: Color = MB.ink) -> some View {
        Text(text).mbText(.body, color: color).fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder private func rules(_ c: AssociationClub, _ leader: Bool) -> some View {
        let n: Int = hub.pooledMembers(of: c, includingYou: false)
        card("Who can join") {
            line(GroupRules.joinWords(c))
            ForEach(GroupRules.entryLines(c), id: \.self) { (l: String) in line(l, color: MB.inkSoft) }
        }
        card("Dues") { line(GroupRules.duesWords(c) + (c.monthlyFee > 0 ? " Taken when a company joins, then every fourth week." : "")) }
        card("What members commit to") {
            if let note = c.commitment { line(note) }
            ForEach(c.standards, id: \.self) { (s: AssociationStandard) in line(s.rule, color: MB.inkSoft) }
            if c.commitment == nil && c.standards.isEmpty { line("Nothing beyond paying the dues.") }
            if !c.standards.isEmpty {
                Text("Checked every fourth week. A miss brings a warning, then a fine of one more month of dues, then removal.")
                    .mbText(.caption, color: MB.inkFaint).fixedSize(horizontal: false, vertical: true)
            }
        }
        card("Group buying") {
            line(GroupPurchasing.words(members: n + 1, rate: GroupPurchasing.rate(members: n + 1, cap: c.discountCap), cap: c.discountCap))
            Text("The discount applies to catalogue supply lines and never goes above \(Int(saturating: (c.discountCap * 100).rounded())) percent in this group.")
                .mbText(.caption, color: MB.inkFaint).fixedSize(horizontal: false, vertical: true)
        }
        if leader {
            Button { editing = true } label: { Text("Change the rules").frame(maxWidth: .infinity) }
                .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                .accessibilityIdentifier("pg-edit")
        }
    }

    @ViewBuilder private func members(_ e: GameEngine, _ c: AssociationClub) -> some View {
        let rows: [AssociationMemberRow] = hub.service.members(of: c)
        let mine: [Company] = e.state.companies.filter { (co: Company) -> Bool in TradeAssociations.membership(e.state, companyID: co.id)?.club.id == c.id }
        let state: AssociationStatus = hub.service.detailStatus(of: c)
        if hub.service.isLive && state != .ready && rows.isEmpty { serverState(c) }
        if !hub.service.isLive || state == .ready || !rows.isEmpty || !mine.isEmpty { memberList(e, c, rows, mine) }
    }

    @ViewBuilder private func memberList(_ e: GameEngine, _ c: AssociationClub, _ rows: [AssociationMemberRow], _ mine: [Company]) -> some View {
        if rows.isEmpty && mine.isEmpty {
            MBEmptyState(drawing: .nothingYet, title: "No members yet.")
        } else {
            MBRowStack {
                ForEach(mine) { (co: Company) in
                    MBRow(title: co.name, subtitle: "Your company",
                          leading: { MBCrestWell(art: EmpireArt.company(co.id, in: e), size: .s44, label: co.name) })
                }
                ForEach(rows) { (r: AssociationMemberRow) in
                    NavigationLink { PlayerProfileView(playerID: r.id) } label: {
                        MBRow(title: r.profile.displayName,
                              subtitle: [r.id == c.ownerID ? "Leader" : nil, r.line, r.profile.level.map { "Level \($0)" }, OnlineCountry.name(r.profile.countryCode)].compactMap { $0 }.joined(separator: " · "),
                              chevron: true,
                              leading: { MBPortrait(face: nil, name: r.profile.displayName, mood: nil, size: .m, label: r.profile.displayName, ring: .none) })
                    }
                    .buttonStyle(MBPressStyle())
                    .accessibilityIdentifier("pg-member-\(r.id)")
                }
            }
            .mbCard(lift: .flat)
        }
    }

    @ViewBuilder private func applications(_ c: AssociationClub) -> some View {
        let list: [GroupApplication] = hub.service.applications(for: c)
        if c.needsApproval != true {
            MBEmptyState(drawing: .nothingYet, title: "This group is open, so nothing waits for you. Turn on \"I accept each member\" in the rules to review applicants.")
        } else if list.isEmpty && hub.service.isLive && hub.service.detailStatus(of: c) != .ready {
            serverState(c)
        } else if list.isEmpty {
            MBEmptyState(drawing: .nothingYet, title: "No applications waiting.")
        } else {
            ForEach(list) { (a: GroupApplication) in
                VStack(alignment: .leading, spacing: MB.Space.s) {
                    Text(a.applicantName).mbText(.cardTitle)
                    Text([a.level.map { "Level \($0)" }, OnlineCountry.name(a.countryCode), a.companyName.isEmpty ? nil : "applies with \(a.companyName)"].compactMap { $0 }.joined(separator: " · "))
                        .mbText(.caption, color: MB.inkSoft)
                    if !a.note.isEmpty { line("\"" + a.note + "\"") }
                    HStack(spacing: MB.Space.s) {
                        MBChip(title: "Decline") { answer(a, accept: false) }
                            .disabled(busy.contains(a.id))
                            .accessibilityIdentifier("pg-decline-\(a.id)")
                        Button("Accept") { answer(a, accept: true) }
                            .buttonStyle(MBPrimaryButtonStyle(size: .small))
                            .disabled(busy.contains(a.id))
                            .accessibilityIdentifier("pg-accept-\(a.id)")
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .mbCard(lift: .flat)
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
                MBHaptics.play(accept ? .stamp : .tick)
                store.show(accept ? "\(a.applicantName) accepted." : "\(a.applicantName) declined.", tone: accept ? "good" : "n")
            } catch {
                problem = AssociationWireText.text(error)
                MBHaptics.play(.refuse)
            }
            busy.remove(a.id)
            await reload()
        }
    }

    @ViewBuilder private func join(_ e: GameEngine, _ c: AssociationClub, _ leader: Bool) -> some View {
        let open: [Company] = e.state.companies.filter { (co: Company) -> Bool in co.status == .open }
        if open.isEmpty {
            MBEmptyState(drawing: .nothingYet, title: "Open a company first. Companies join groups, not players.")
        } else {
            Text(c.needsApproval == true && !leader ? "The leader accepts each member. Apply with a company; once accepted, you join and the dues start." : "Pick the company that joins.")
                .mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            ForEach(open) { (co: Company) in companyCard(e, c, co, leader) }
        }
    }

    private func companyCard(_ e: GameEngine, _ c: AssociationClub, _ co: Company, _ leader: Bool) -> some View {
        let held: AssociationMembership? = TradeAssociations.membership(e.state, companyID: co.id)
        let unmet: [String] = GroupRules.unmet(c, level: e.playerLevel.level, tradeName: e.tradeName(co), region: co.countryCode)
        let app: GroupApplication? = hub.service.myApplication(to: c, companyKey: "\(co.id)")
        let id: Int = co.id
        let member: Bool = held?.club.id == c.id
        return VStack(alignment: .leading, spacing: MB.Space.s) {
            HStack(spacing: MB.Space.m) {
                MBCrestWell(art: EmpireArt.company(co.id, in: e), size: .s44, label: co.name)
                Text(co.name).mbText(.cardTitle)
                Spacer(minLength: MB.Space.s)
                if member { MBStatusPill(text: "Member", state: .ok).transition(.mbCard) }
            }
            if member {
                Button { consequence = AssociationChoice(club: c, companyID: id, join: false) } label: { Text("Leave the group").frame(maxWidth: .infinity) }
                    .buttonStyle(MBSecondaryButtonStyle(size: .regular)).accessibilityIdentifier("pg-leave-\(id)")
            } else if let other = held {
                Text("Belongs to \(other.club.name). Leave that group first.").mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            } else if !unmet.isEmpty {
                ForEach(unmet, id: \.self) { (l: String) in Text(l).mbText(.caption, color: MB.loss).fixedSize(horizontal: false, vertical: true) }
            } else if c.needsApproval != true || leader || app?.status == .accepted {
                if app?.status == .accepted { Text("Accepted by the leader.").mbText(.caption, color: MB.gain) }
                Button { consequence = AssociationChoice(club: c, companyID: id, join: true) } label: { Text("Join").frame(maxWidth: .infinity) }
                    .buttonStyle(MBPrimaryButtonStyle(size: .regular)).accessibilityIdentifier("pg-join-\(id)")
            } else if app?.status == .pending {
                Text("Sent. Waiting for the leader to answer.").mbText(.caption, color: MB.inkSoft)
                Button { Task { await reload() } } label: { Text("Check for an answer").frame(maxWidth: .infinity) }
                    .buttonStyle(MBSecondaryButtonStyle(size: .regular)).accessibilityIdentifier("pg-check-\(id)")
            } else {
                if app?.status == .declined { Text("The leader declined this application. You can apply again.").mbText(.caption, color: MB.loss).fixedSize(horizontal: false, vertical: true) }
                MBField(text: Binding(get: { notes[id] ?? "" }, set: { notes[id] = String($0.prefix(200)) }), placeholder: "Why do you want to join? (optional)", lines: 1...3)
                    .accessibilityIdentifier("pg-note-\(id)")
                Button { send(e, c, co) } label: { Text("Apply").frame(maxWidth: .infinity) }
                    .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                    .environment(\.mbButtonLoading, busy.contains("apply.\(id)"))
                    .disabled(busy.contains("apply.\(id)"))
                    .accessibilityIdentifier("pg-apply-\(id)")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .animation(MBMotion.enter, value: member)
        .mbCard(lift: .flat)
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
                MBHaptics.play(.stamp)
                store.show("Applied to \(c.name). The leader answers soon.", tone: "good")
            } catch {
                problem = AssociationWireText.text(error)
                MBHaptics.play(.refuse)
            }
            busy.remove(key)
        }
    }
}
