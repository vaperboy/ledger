import SwiftUI
import GameCore
import Countries
import Businesses
import Employees
import Simulation

struct CompanyTeam: View {
    @Environment(GameStore.self) var store
    var engine: GameEngine
    var company: Company
    @State private var hiring = false
    @State private var hireRole: String?
    @State private var showPerks = false
    @State private var showLayoff = false
    @State private var showPay = false
    @State private var showManager = false
    @State private var pending: PendingAction?

    var body: some View {
        let id = company.id
        let summary = store.summary("team.\(id)") { TeamWallSummary.make($0, companyID: id) } ?? nil
        let currency: Currency? = store.memo("team-currency.\(id)") { e in e.state.company(id).map { e.currency(for: $0) } } ?? nil
        VStack(alignment: .leading, spacing: MB.Space.gutter) {
            if let summary, let currency {
                let empty: Bool = summary.headcount == 0 && summary.manager == nil
                if empty {
                    TeamEmpty(companyID: id, currency: currency, summary: summary, onHire: hire, onManager: { showManager = true }, onMove: askMove)
                } else {
                    TeamHeadline(summary: summary, currency: currency, onMove: askMove)
                }
                TeamThankYous(companyID: id)
                if !empty {
                    VStack(alignment: .leading, spacing: 0) {
                        TeamWall(summary: summary) {
                            if CompanyManagement.showsRoster(company) {
                                TeamManagerRow(summary: summary, currency: currency) { showManager = true }
                            }
                        }
                        .coachAnchor(.teamWall)
                        if !summary.openRoles.isEmpty {
                            TeamOpenPlaces(roles: summary.openRoles, currency: currency, full: summary.hireBlock != nil, onHire: { (role: String) in hire(role) })
                        }
                    }
                }
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: MB.Space.s) { pageButtons }
                    VStack(spacing: MB.Space.s) { pageButtons }
                }
                if summary.canLayOff {
                    Button("Cut the wage bill") { showLayoff = true }
                        .buttonStyle(MBQuietButtonStyle(textOnly: true))
                        .frame(maxWidth: .infinity)
                        .accessibilityIdentifier("team-layoff")
                }
            }
        }
        .mbConfirm($pending)
        .navigationDestination(isPresented: $showPay) {
            TeamPayScreen(companyID: id)
        }
        .navigationDestination(isPresented: $showLayoff) {
            MBScroll(lazy: false) {
                LayoffPage(companyID: id, counts: summary?.layoffCounts ?? [], onClose: { showLayoff = false })
                    .padding(.bottom, MB.Space.xl)
            }
            .mbScreen(title: "Pay less", subtitle: company.name)
            .modifier(CompanyColours(companyID: id))
        }
        .navigationDestination(isPresented: $hiring) {
            HireWorkersView(companyID: id, startRole: hireRole)
        }
        .navigationDestination(isPresented: $showManager) {
            ManagerPage(companyID: id)
        }
        .navigationDestination(isPresented: $showPerks) {
            MBScroll(lazy: false) {
                CompanyPerksPopup(companyID: id, onClose: { showPerks = false })
                    .padding(.bottom, MB.Space.xl)
            }
            .scrollClipDisabled()
            .mbScreen(title: "Perks", subtitle: company.name)
            .modifier(CompanyColours(companyID: id))
        }
        .navigationDestination(item: Binding<WorkerPopupRef?>(get: { store.workerPopup }, set: { store.workerPopup = $0 })) { w in
            WorkerProfilePage(worker: w, companyName: company.name)
        }
    }

    private func hire(_ role: String?) {
        hireRole = role
        hiring = true
    }

    private func askMove() {
        let cid = company.id
        pending = PendingAction(title: "Move to bigger premises?", message: "Cost: the move is paid now. Benefit: there is room to hire. Risk: you need the cash.",
                                button: "Move", tone: .info, icon: "house") {
            switch store.act({ $0.moveForRoom(companyID: cid) }) {
            case .ok?: store.show("Moved to bigger premises. There is room to hire.", tone: "good")
            case .notEnoughCash?: store.show("Not enough cash to move to bigger premises.", tone: "warn")
            case .bad?: store.show("No bigger premises could be taken now.", tone: "warn")
            case nil: break
            }
        }
    }

    @ViewBuilder private var pageButtons: some View {
        Button { showPerks = true } label: { Text("Perks").frame(maxWidth: .infinity) }
            .buttonStyle(MBSecondaryButtonStyle(size: .large))
            .accessibilityIdentifier("team-perks")
        Button { showPay = true } label: { Text("Pay and hours").frame(maxWidth: .infinity) }
            .buttonStyle(MBSecondaryButtonStyle(size: .large))
            .accessibilityIdentifier("team-pay")
    }
}

struct TeamHireButton: View {
    @Environment(GameStore.self) var store
    var companyID: Int
    @State private var hiring = false

    var body: some View {
        let id = companyID
        let summary = store.summary("team.\(id)") { TeamWallSummary.make($0, companyID: id) } ?? nil
        Group {
            if let summary, summary.headcount > 0 || summary.manager != nil {
                let full: Bool = summary.hireBlock != nil
                PictureButton(icon: .plus, label: "Hire") { hiring = true }
                    .disabled(full)
                    .opacity(full ? 0.35 : 1)
                    .coachAnchor(.teamHire, enabled: !full)
                    .accessibilityIdentifier("team-hire-workers")
            } else {
                Color.clear.frame(width: 46, height: 1).accessibilityHidden(true)
            }
        }
        .navigationDestination(isPresented: $hiring) {
            HireWorkersView(companyID: id, startRole: nil)
        }
    }
}

struct TeamNeedSummary: ScreenSummary {
    struct Role: Equatable, Sendable, Identifiable {
        var id: String
        var name: String
        var count: Int
        var pay: Double
        var suggested: Bool = false
    }

    struct Candidate: Equatable, Sendable, Identifiable {
        var id: Int
        var name: String
        var face: String?
        var role: String
        var roleName: String
        var ask: Double
    }

    var roles: [Role]
    var candidates: [Candidate]
    var lost: Int
    var soldOut: Int
    var block: String?
    var city: String = ""

    var headline: String { lost > 0 ? "\(lost.countText("customer")) gave up waiting" : "No staff yet" }

    var reason: String {
        if lost > 0 { return "That was yesterday. You have no staff yet." }
        if soldOut > 0 { return "\(CompanyHourWords.soldOut(soldOut)) on the last day. Order more stock." }
        return Self.plainReason
    }

    static let plainReason = "Hire people to cover the work."

    static func openRoles(_ e: GameEngine, companyID: Int) -> [Role] {
        e.teamOpenings(companyID: companyID).map { (r: TeamOpening) -> Role in
            Role(id: r.role, name: r.name, count: r.count, pay: e.goingRate(for: .worker(role: r.role), companyID: companyID), suggested: r.suggested)
        }
    }

    static func make(_ e: GameEngine, companyID: Int) -> TeamNeedSummary {
        let options: [RoleOption] = e.recommendedRoles(companyID: companyID)
        let waiting: [Candidate] = e.applicants(companyID: companyID).prefix(3).map { (a: Applicant) -> Candidate in
            Candidate(id: a.personID, name: a.name, face: a.faceKey, role: a.role,
                      roleName: options.first(where: { (o: RoleOption) -> Bool in o.id == a.role })?.name ?? (a.role.prefix(1).uppercased() + a.role.dropFirst()),
                      ask: e.applicantAskPreview(personID: a.personID, companyID: companyID)?.ask ?? a.marketMonthly)
        }
        let hours = e.customerHours(companyID: companyID)
        let city: String = e.state.company(companyID).map { CompanyIdentity.make(e, $0, ownerName: "").city } ?? ""
        return TeamNeedSummary(
            roles: openRoles(e, companyID: companyID),
            candidates: waiting, lost: hours?.turnedAway ?? 0, soldOut: hours?.soldOut ?? 0, block: e.hireBlock(companyID: companyID), city: city)
    }
}

private struct TeamEmpty: View {
    @Environment(GameStore.self) var store
    @Environment(\.dynamicTypeSize) private var type
    var companyID: Int
    var currency: Currency
    var summary: TeamWallSummary
    var onHire: (String?) -> Void
    var onManager: () -> Void
    var onMove: () -> Void

    var body: some View {
        let id: Int = companyID
        let s: TeamNeedSummary? = store.summary("teamNeed.\(id)") { (e: GameEngine) -> TeamNeedSummary in TeamNeedSummary.make(e, companyID: id) }
        VStack(alignment: .leading, spacing: MB.Space.xl) {
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                Text(s.flatMap { $0.lost > 0 ? $0.headline : nil } ?? store.engine?.noStaffWords(companyID: id) ?? "No staff yet").mbText(.pageTitle).fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                Text(s.map { $0.lost > 0 ? $0.reason : TeamNeedSummary.plainReason } ?? TeamNeedSummary.plainReason)
                    .mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            }
            if let s, !s.roles.isEmpty { needed(s.roles, city: s.city) }
            if summary.hireBlock != nil {
                TeamFull(summary: summary, onMove: onMove)
            } else {
                Button { onHire(nil) } label: { Text("Hire people").frame(maxWidth: .infinity) }
                    .buttonStyle(MBPrimaryButtonStyle(size: .large))
                    .coachAnchor(.teamHire)
                    .accessibilityIdentifier("team-hire-workers")
            }
            if let s, !s.candidates.isEmpty { applied(s.candidates) }
            if let co = store.engine?.state.company(id), CompanyManagement.showsRoster(co) {
                TeamManagerRow(summary: summary, currency: currency, onOpen: onManager)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("empty-team")
    }

    private func needed(_ roles: [TeamNeedSummary.Role], city: String) -> some View {
        let rows: [[TeamNeedSummary.Role]] = stride(from: 0, to: roles.count, by: 3).map { Array(roles[$0 ..< min($0 + 3, roles.count)]) }
        return VStack(alignment: .leading, spacing: MB.Space.l) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Who you need").mbText(.name)
                    Spacer(minLength: MB.Space.s)
                    averageWords(city)
                }
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text("Who you need").mbText(.name)
                    averageWords(city)
                }
            }
            if type.isAccessibilitySize {
                ForEach(roles) { (r: TeamNeedSummary.Role) in need(r) }
            } else {
                ForEach(Array(rows.enumerated()), id: \.offset) { (_: Int, row: [TeamNeedSummary.Role]) in
                    HStack(alignment: .top, spacing: MB.Space.l) {
                        ForEach(row) { (r: TeamNeedSummary.Role) in
                            if r.id != row.first?.id { Rectangle().fill(MB.hair).frame(width: MB.Stroke.hair) }
                            need(r)
                        }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private func averageWords(_ city: String) -> some View {
        Text(city.isEmpty ? "City average a month" : "\(city) average a month").mbText(.caption, color: MB.inkSoft)
    }

    private func need(_ r: TeamNeedSummary.Role) -> some View {
        Button {
            MBHaptics.play(.tick)
            onHire(r.id)
        } label: {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                HStack(spacing: -MB.Space.m) {
                    ForEach(0 ..< min(max(1, r.count), 2), id: \.self) { (_: Int) in DashedPlace(plus: true) }
                }
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(TeamWords.counted(r.count, r.name)).mbText(.name).fixedSize(horizontal: false, vertical: true)
                    Text(currency.amount(r.pay)).mbText(.caption, color: MB.inkSoft).lineLimit(1).minimumScaleFactor(0.7)
                }
                .multilineTextAlignment(.leading)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(MB.Space.m)
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .padding(-MB.Space.m)
        .accessibilityIdentifier("team-need-\(r.id)")
    }

    private func applied(_ people: [TeamNeedSummary.Candidate]) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("Waiting to hear from you").mbText(.name)
            VStack(spacing: 0) {
                ForEach(people) { (p: TeamNeedSummary.Candidate) in
                    MBHairline()
                    Button { MBHaptics.play(.tick); onHire(p.role) } label: {
                        TeamRow(title: p.name, note: "\(p.roleName), asks \(currency.amount(p.ask)) a month", chevron: 0) {
                            MBPortrait(face: p.face.map { MBArtKey.face($0) }, name: p.name, mood: nil, size: .m, label: p.name, ring: .none)
                        }
                    }
                    .buttonStyle(MBRowButtonStyle())
                    .accessibilityIdentifier("team-candidate-\(p.id)")
                }
            }
        }
    }
}

struct TeamManagerRow: View {
    var summary: TeamWallSummary
    var currency: Currency
    var onOpen: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            MBHairline()
            if let m = summary.manager {
                Button { MBHaptics.play(.tick); onOpen() } label: {
                    TeamRow(title: "\(m.firstName), manager", note: summary.managerNote, noteCaution: summary.managerCaution,
                            amount: m.monthlyWage > 0 ? currency.amount(m.monthlyWage) : nil) {
                        MBPortrait(face: m.face.map { MBArtKey.face($0) }, name: m.name, mood: nil, size: .m, label: m.name, ring: .none)
                    }
                }
                .buttonStyle(MBPressStyle())
                .accessibilityIdentifier("manager-row")
            } else {
                HStack(spacing: MB.Space.m) {
                    DashedPlace()
                    VStack(alignment: .leading, spacing: MB.Space.xxs) {
                        Text("Manager").mbText(.name)
                        Text(summary.ownHours != nil ? "You do this job now" : "No one runs it day to day")
                            .mbText(.caption, color: summary.ownHours != nil ? MB.inkSoft : MB.caution)
                    }
                    .accessibilityElement(children: .combine)
                    Spacer(minLength: MB.Space.s)
                    Button(summary.ownHours != nil ? "Find one" : "Hire") { onOpen() }
                        .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                        .mbFixedUnlessLarge()
                        .accessibilityLabel("Hire a manager")
                        .accessibilityIdentifier("manager-row")
                }
                .padding(.vertical, MB.Space.m)
            }
        }
    }
}

private struct TeamFull: View {
    var summary: TeamWallSummary
    var onMove: () -> Void

    var body: some View {
        if summary.canMove {
            Button { onMove() } label: { Text(TeamWords.moveButton(home: summary.atHome)).frame(maxWidth: .infinity) }
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                .accessibilityIdentifier("team-move")
        }
    }
}

private struct TeamHeadline: View {
    var summary: TeamWallSummary
    var currency: Currency
    var onMove: () -> Void

    private var full: Bool { summary.hireBlock != nil }

    private var line: String {
        if full { return TeamWords.fullLine(home: summary.atHome, capacity: summary.capacity) }
        if !summary.teamLine.isEmpty { return summary.teamLine }
        return PayWords.team(summary.people, inAll: currency.amount(summary.monthlyCost))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.l) {
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                Text(full ? TeamWords.officeFull(home: summary.atHome) : summary.headline)
                    .mbText(.pageTitle).fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                Text(line).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("people-cost-card")
            }
            if full { TeamFull(summary: summary, onMove: onMove) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct TeamOpenPlaces: View {
    var roles: [TeamNeedSummary.Role]
    var currency: Currency
    var full: Bool
    var onHire: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if roles.allSatisfy(\.suggested) {
                Text("Could help you").mbText(.caption, color: MB.inkSoft).padding(.vertical, MB.Space.s)
            }
            ForEach(roles) { (r: TeamNeedSummary.Role) in
                let away: Bool = full && !Workplaces.needsPlace(role: r.id)
                let blocked: Bool = full && !away
                MBHairline()
                HStack(spacing: MB.Space.m) {
                    DashedPlace()
                    VStack(alignment: .leading, spacing: MB.Space.xxs) {
                        Text(r.count > 1 ? TeamWords.counted(r.count, r.name) : r.name).mbText(.name)
                        Text(away ? "Needs no desk" : "City average \(currency.amount(r.pay))").mbText(.caption, color: MB.inkSoft)
                    }
                    .accessibilityElement(children: .combine)
                    Spacer(minLength: MB.Space.s)
                    button(r, primary: !full && r.id == roles.first?.id, blocked: blocked)
                }
                .padding(.vertical, MB.Space.m)
            }
        }
    }

    @ViewBuilder private func button(_ r: TeamNeedSummary.Role, primary: Bool, blocked: Bool) -> some View {
        let base = Button("Hire") { onHire(r.id) }
        Group {
            if primary {
                base.buttonStyle(MBPrimaryButtonStyle(size: .regular))
            } else {
                base.buttonStyle(MBSecondaryButtonStyle(size: .regular))
            }
        }
        .mbFixedUnlessLarge()
        .disabled(blocked)
        .accessibilityLabel("Hire \(r.name)")
        .accessibilityIdentifier("team-need-\(r.id)")
    }
}
