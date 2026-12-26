import SwiftUI
import GameCore
import Countries
import Employees
import Businesses
import Simulation

func roleLabel(_ id: String) -> String { id.prefix(1).uppercased() + id.dropFirst() }

enum StaffIssue {
    static func list(_ m: StaffMember) -> [String] {
        var out: [String] = []
        if m.noticeWeeks > 0 { out.append("on notice") }
        if let f = m.value("flag").isNull ? nil : m.str("flag"), let t = StaffProfile.problemText[f] { out.append(t) }
        if m.sickUntilWeek != nil { out.append("off sick") }
        if m.tiredness > 60 { out.append("tired") }
        if m.int("warn") > 0 { out.append("\(m.int("warn")) warning\(m.int("warn") == 1 ? "" : "s")") }
        return out
    }
    static func worried(issue: String?, mood: String) -> Bool { issue != nil || mood == "Unhappy" || mood == "Leaving" }
    static func firstProblem(_ m: StaffMember) -> String? { list(m).first { !$0.hasSuffix("warning") && !$0.hasSuffix("warnings") } }
}

struct TeamWallSummary: ScreenSummary {
    struct Face: Equatable, Sendable, Identifiable {
        let id: Int
        var name: String
        var firstName: String
        var role: String
        var roleName: String
        var face: String?
        var mood: Double?
        var moodWord: String
        var monthlyWage: Double
        var onNotice: Bool
        var issue: String?
        var note: String = ""
        var worried: Bool = false
        var skill: String = ""
        var wantsPay: Bool = false
        var awayFromDesk: Bool = false

        var line: String {
            if awayFromDesk && !worried && !wantsPay { return "Works away, no desk" }
            return worried || wantsPay || skill.isEmpty ? note : note + ", " + skill
        }
    }

    struct RoleGroup: Equatable, Sendable, Identifiable {
        let id: String
        var name: String
        var members: [Face]
        var monthlyWage: Double
    }

    var companyID: Int
    var currencyCode: String
    var headcount: Int
    var monthlyCost: Double
    var manager: Face?
    var toCheck: [Face]
    var everyone: [Face]
    var groups: [RoleGroup]
    var hireBlock: String?
    var canLayOff: Bool
    var layoffCounts: [Int]
    var openRoles: [TeamNeedSummary.Role] = []
    var lost: Int = 0
    var soldOut: Int = 0
    var ownHours: Int? = nil
    var managerNote: String = ""
    var managerCaution = false
    var atHome = false
    var capacity = 0
    var canMove = false

    var openPlaces: Int { openRoles.filter { !$0.suggested }.reduce(0) { $0 + $1.count } }

    var people: Int { headcount + (manager == nil ? 0 : 1) }

    var headline: String {
        if openPlaces > 0 { return openPlaces == 1 ? "1 place is empty" : "\(openPlaces) places are empty" }
        if toCheck.count == 1 { return "\(toCheck[0].firstName) needs you" }
        if toCheck.count > 1 { return "\(toCheck.count) people need you" }
        if headcount == 0 { return "No workers yet" }
        return "Everyone is in place"
    }

    var teamLine: String {
        var team: TeamWallSummary = self
        team.soldOut = 0
        return team.subline
    }

    var subline: String {
        if lost > 0 { return "\(lost.countText("customer")) gave up waiting on the last day." }
        if soldOut > 0 { return "\(CompanyHourWords.soldOut(soldOut)) on the last day. Order more stock." }
        if let f = toCheck.first { return "\(f.firstName): \(f.note.prefix(1).lowercased() + f.note.dropFirst())." }
        if let ownHours { return TeamWords.youRunIt(ownHours) }
        return ""
    }

    static func note(word: String, issue: String?, reason: String?) -> String {
        let raw: String
        if let issue { raw = issue }
        else if let reason, ["Unhappy", "Mixed", "Leaving"].contains(word) { raw = reason }
        else { raw = word }
        return raw.prefix(1).uppercased() + raw.dropFirst()
    }

    static func make(_ e: GameEngine, companyID: Int) -> TeamWallSummary? {
        guard let co = e.state.company(companyID) else { return nil }
        let cur = e.currency(for: co)
        let metrics = e.teamMetrics(companyID: companyID)
        let block = e.hireBlock(companyID: companyID)
        let faces: [Face] = e.state.staff(of: co).map { m in
            let person = e.state.people[m.id]
            let name = person?.name ?? roleLabel(m.role)
            let profile = e.workerProfile(companyID: companyID, employeeID: m.id)
            let word = profile?.mood ?? ""
            let issue = StaffIssue.firstProblem(m)
            let wantsPay: Bool = issue == nil && (profile?.moodBad.contains(StaffProfile.underpaidReason) ?? false)
            return Face(id: m.id, name: name, firstName: name.split(separator: " ").first.map(String.init) ?? name, role: m.role,
                        roleName: profile?.roleName ?? roleLabel(m.role), face: person?.faceKey, mood: MoodScale.value(word),
                        moodWord: word, monthlyWage: m.monthlyWage, onNotice: m.noticeWeeks > 0, issue: issue,
                        note: wantsPay ? "Would like more pay" : note(word: word, issue: issue, reason: profile?.moodBad.first),
                        worried: StaffIssue.worried(issue: issue, mood: word),
                        skill: profile.map { WorkerProfileSummary.skillText($0.skillStars) + " skill" } ?? "",
                        wantsPay: wantsPay, awayFromDesk: block != nil && !Workplaces.needsPlace(role: m.role))
        }
        let ordered = faces.sorted { ($0.role, $0.name) < ($1.role, $1.name) }
        let everyone = ordered.filter { $0.issue == nil }
        var groups: [RoleGroup] = []
        if e.state.staff(of: co).count > 12 {
            groups = Dictionary(grouping: everyone, by: { $0.role }).map { key, members in
                RoleGroup(id: key, name: members.first?.roleName ?? roleLabel(key), members: members, monthlyWage: members.reduce(0) { $0 + $1.monthlyWage })
            }.sorted { $0.members.count != $1.members.count ? $0.members.count > $1.members.count : $0.name < $1.name }
        }
        var manager: Face?
        if let mid = co.managerID {
            let person = e.state.people[mid]
            let name = person?.name ?? "Manager"
            manager = Face(id: mid, name: name, firstName: name.split(separator: " ").first.map(String.init) ?? name, role: "manager", roleName: "Manager",
                           face: person?.faceKey, mood: nil, moodWord: "", monthlyWage: e.state.managerWage(ofBusiness: co.id), onNotice: false, issue: nil)
        }
        let hours = e.customerHours(companyID: companyID)
        let ownHours: Int? = co.managerID == nil && CompanyRunner.of(co, e).short == "Run by you" ? Int(saturating: co.ownerHours.rounded()) : nil
        let asks: Int = co.managerID == nil ? 0 : e.managerDesk(companyID: companyID)?.asks.count ?? 0
        let leaving: Bool = co.managerID != nil && !co.value("mgrNotice").isNull
        let places = e.workplaces(companyID: companyID)
        return TeamWallSummary(
            companyID: companyID, currencyCode: cur.country.currencyCode, headcount: e.state.staff(of: co).count, monthlyCost: metrics?.totalMonthlyCost ?? 0,
            manager: manager, toCheck: ordered.filter { $0.issue != nil }, everyone: everyone, groups: groups,
            hireBlock: block, canLayOff: e.state.staff(of: co).count > 1,
            layoffCounts: [1, 2, 3, 5].filter { $0 < e.state.staff(of: co).count },
            openRoles: TeamNeedSummary.openRoles(e, companyID: companyID),
            lost: hours?.turnedAway ?? 0, soldOut: hours?.soldOut ?? 0,
            ownHours: ownHours, managerNote: TeamWords.managerNote(questions: asks, leaving: leaving), managerCaution: asks > 0 || leaving,
            atHome: places?.placeKind == "home", capacity: places?.capacity ?? 0,
            canMove: block != nil && e.roomListing(companyID: companyID) != nil)
    }
}

private extension View {
    func rosterButton(label: String, value: String, id: String) -> some View {
        accessibilityElement(children: .ignore)
            .accessibilityLabel(label)
            .accessibilityValue(value)
            .accessibilityAddTraits(.isButton)
            .accessibilityIdentifier(id)
    }
}

struct TeamWall<Lead: View>: View {
    @Environment(GameStore.self) var store
    @Environment(\.mbMotion) private var motion
    var summary: TeamWallSummary
    @ViewBuilder var lead: () -> Lead
    @State private var shown: TeamWallSummary?
    @State private var leaving: Set<Int> = []
    @State private var arriving: Set<Int> = []
    @State private var openGroups: Set<String> = []
    @State private var query = ""
    @State private var visible = false

    private var currency: Currency? {
        let id = summary.companyID
        return store.memo("team-currency.\(id)") { e in e.state.company(id).map { e.currency(for: $0) } } ?? nil
    }

    private var tileTransition: AnyTransition {
        if motion.reduceMotion { return .opacity }
        return .asymmetric(
            insertion: .opacity.combined(with: .offset(y: -16)).combined(with: .scale(scale: 0.8)),
            removal: .opacity.combined(with: .offset(y: 12)))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let wall = shown, let currency {
                if wall.headcount > 12 {
                    MBField(text: $query, message: nil)
                        .overlay(alignment: .leading) {
                            if query.isEmpty { Text("Search by name or job").mbText(.body, color: MB.inkSoft).padding(.leading, MB.Space.m).allowsHitTesting(false) }
                        }
                        .padding(.bottom, MB.Space.s)
                }
                if !query.trimmingCharacters(in: .whitespaces).isEmpty {
                    results(wall, currency)
                } else {
                    lead()
                    wallBody(wall, currency)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onAppear { visible = true; apply(summary, delay: 0.42) }
        .onDisappear { visible = false }
        .onChange(of: summary) { _, new in apply(new, delay: 0) }
        .onChange(of: store.workerPopup) { _, w in if w == nil { apply(summary, delay: 0.35) } }
    }

    @ViewBuilder private func results(_ wall: TeamWallSummary, _ currency: Currency) -> some View {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        let hits = (wall.toCheck + wall.everyone).filter { $0.name.lowercased().contains(q) || $0.roleName.lowercased().contains(q) }
        if hits.isEmpty {
            MBEmptyState.nothingFound(title: "No one matches \"\(query)\"")
        } else {
            rows(hits, currency)
        }
    }

    @ViewBuilder private func wallBody(_ wall: TeamWallSummary, _ currency: Currency) -> some View {
        if !wall.toCheck.isEmpty {
            rows(wall.toCheck, currency)
        }
        if wall.groups.isEmpty {
            rows(wall.everyone, currency)
        } else {
            groupRows(wall, currency)
        }
    }

    private func rows(_ faces: [TeamWallSummary.Face], _ currency: Currency) -> some View {
        LazyVStack(spacing: 0) {
            ForEach(faces) { f in
                personRow(f, currency)
                    .transition(tileTransition)
            }
        }
    }

    private func personRow(_ f: TeamWallSummary.Face, _ currency: Currency) -> some View {
        let state: MBPortrait.State = leaving.contains(f.id) ? .leaving : arriving.contains(f.id) ? .new : .rest
        return VStack(spacing: 0) {
            MBHairline()
            Button { open(f) } label: {
                TeamRow(title: "\(f.firstName), \(f.roleName.lowercased())", note: f.line, amount: currency.amount(f.monthlyWage),
                        caution: f.worried || f.wantsPay) {
                    MBPortrait(face: f.face.map { MBArtKey.face($0) }, name: f.name, mood: nil, size: .m, label: f.name, ring: .none, state: state)
                }
            }
            .buttonStyle(MBPressStyle())
            .rosterButton(label: "\(f.name), \(f.roleName.lowercased())", value: f.issue ?? currency.amount(f.monthlyWage), id: "team-worker-\(f.id)")
        }
    }

    private func groupRows(_ wall: TeamWallSummary, _ currency: Currency) -> some View {
        LazyVStack(spacing: 0) {
            ForEach(wall.groups) { g in
                groupRow(g, currency)
                if openGroups.contains(g.id) {
                    rows(g.members, currency)
                        .padding(.leading, MB.Space.l)
                        .transition(.opacity)
                }
            }
        }
    }

    private func groupRow(_ g: TeamWallSummary.RoleGroup, _ currency: Currency) -> some View {
        VStack(spacing: 0) {
            MBHairline()
            Button {
                withAnimation(MBMotion.resolved(.enter, motion)) {
                    if openGroups.contains(g.id) { openGroups.remove(g.id) } else { openGroups.insert(g.id) }
                }
            } label: {
                TeamRow(title: TeamWords.plural(g.name), note: "\(g.members.count) people", amount: currency.amount(g.monthlyWage),
                        chevron: openGroups.contains(g.id) ? 90 : 0) {
                    MBPortrait(face: g.members.first?.face.map { MBArtKey.face($0) }, name: g.members.first?.name ?? "", mood: nil, size: .m,
                               label: "\(g.name), \(g.members.count) people", ring: .none, count: g.members.count > 1 ? g.members.count - 1 : nil)
                }
            }
            .buttonStyle(MBPressStyle())
            .rosterButton(label: "\(g.name), \(g.members.count) people", value: currency.amount(g.monthlyWage), id: "team-group-\(g.id)")
        }
    }

    private func open(_ f: TeamWallSummary.Face) {
        store.workerPopup = WorkerPopupRef(id: f.id, companyID: summary.companyID, name: f.name)
    }

    private func apply(_ next: TeamWallSummary, delay: Double) {
        guard shown != nil else {
            shown = next
            _ = TeamWallMemory.shared.take(companyID: next.companyID)
            return
        }
        guard visible, store.workerPopup == nil else { return }
        Task {
            await pause(delay)
            await run()
        }
    }

    private func pause(_ seconds: Double) async {
        try? await Task.sleep(for: .seconds(seconds / MBMotion.speed))
    }

    private func run() async {
        guard let current = shown, visible, store.workerPopup == nil else { return }
        let next = summary
        guard current != next else { return }
        let memory = TeamWallMemory.shared.take(companyID: next.companyID)
        let before = Set(current.toCheck.map(\.id) + current.everyone.map(\.id))
        let after = Set(next.toCheck.map(\.id) + next.everyone.map(\.id))
        let gone = before.subtracting(after).intersection(memory.leaves)
        let added = after.subtracting(before).intersection(memory.joins)
        guard !gone.isEmpty || !added.isEmpty else {
            withAnimation(MBMotion.resolved(.fade, motion)) { shown = next }
            return
        }
        if !gone.isEmpty {
            let order = (current.toCheck + current.everyone).map(\.id).filter { gone.contains($0) }
            for (k, id) in order.enumerated() {
                if k > 0 { await pause(0.12) }
                if k == 0 {
                    MBHaptics.play(.personLeave)
                    MBSound.play(.personLeave)
                }
                withAnimation(MBMotion.resolved(.fade, motion)) { _ = leaving.insert(id) }
            }
            await pause(0.3)
            withAnimation(MBMotion.resolved(.exit, motion)) {
                shown = next
                leaving = []
            }
            if !added.isEmpty { await pause(0.35) }
        }
        if !added.isEmpty {
            arriving = added
            MBHaptics.play(.personJoin)
            MBSound.play(.personJoin)
            withAnimation(MBMotion.resolved(.enter, motion)) { shown = next }
            await pause(0.6)
            arriving = []
        }
    }
}

struct TeamRow<Leading: View>: View {
    var title: String
    var note: String
    var noteCaution = false
    var amount: String? = nil
    var caution = false
    var chevron: Double? = nil
    @ViewBuilder var leading: () -> Leading
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        HStack(spacing: MB.Space.m) {
            leading()
            if type.isAccessibilitySize {
                VStack(alignment: .leading, spacing: MB.Space.xs) {
                    words
                    figures(.leading)
                }
                Spacer(minLength: 0)
            } else {
                words
                Spacer(minLength: MB.Space.s)
                figures(.trailing)
            }
            if let chevron {
                MBIconView(.chevron, size: MB.Icon.s, color: MB.inkFaint).rotationEffect(.degrees(chevron))
            }
        }
        .padding(.vertical, MB.Space.m)
        .frame(maxWidth: .infinity, minHeight: MB.Space.touch, alignment: .leading)
        .contentShape(Rectangle())
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            Text(title).mbText(.name)
            Text(note).mbText(.caption, color: noteCaution ? MB.caution : MB.inkSoft)
        }
        .multilineTextAlignment(.leading)
    }

    @ViewBuilder private func figures(_ side: HorizontalAlignment) -> some View {
        if let amount {
            VStack(alignment: side, spacing: MB.Space.xxs) {
                Text(amount).mbText(.rowFigure, color: caution ? MB.caution : MB.ink).lineLimit(1).minimumScaleFactor(0.7)
                Text("a month").mbText(.caption, color: MB.inkSoft)
            }
        }
    }
}

struct LayoffPage: View {
    @Environment(GameStore.self) var store
    var companyID: Int
    var counts: [Int]
    var onClose: () -> Void
    @State private var count: Int
    @State private var effect: StaffProfile.LayoffEffect?

    init(companyID: Int, counts: [Int], onClose: @escaping () -> Void) {
        self.companyID = companyID
        self.counts = counts
        self.onClose = onClose
        _count = State(initialValue: counts.first ?? 1)
    }

    private var currency: Currency? {
        let id = companyID
        return store.memo("team-currency.\(id)") { e in e.state.company(id).map { e.currency(for: $0) } } ?? nil
    }

    static func timeHere(_ weeks: Int) -> String {
        let months: Int = weeks * 12 / 52
        return months < 2 ? HireWords.tenure(weeks) : "\(months) months here"
    }

    static func letGoTitle(_ n: Int) -> String {
        if n == 1 { return "Let them go" }
        return n == 2 ? "Let both go" : "Let all \(n) go"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.l) {
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                Text("Cut the wage bill").mbText(.pageTitle).fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                Text("Think twice. The others notice.").mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            }
            if counts.count > 1 {
                HStack(spacing: MB.Space.s) {
                    ForEach(counts, id: \.self) { (n: Int) in
                        MBChip(title: "\(n)", isSelected: n == count) { count = n }
                    }
                }
            }
            if let effect, let currency {
                if effect.people.isEmpty {
                    Text("Everyone here was promised their job stays.").mbText(.body, color: MB.caution).fixedSize(horizontal: false, vertical: true)
                } else {
                    VStack(spacing: 0) {
                        ForEach(effect.people) { (p: StaffProfile.LayoffPerson) in
                            MBHairline()
                            row(p, currency)
                        }
                    }
                    totals(effect, currency)
                    if effect.placesShort > 0 {
                        Text("The staffing plan will be \(effect.placesShort.countText("person", plural: "people")) short.")
                            .mbText(.body, color: MB.loss).fixedSize(horizontal: false, vertical: true)
                    }
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: MB.Space.s) { choices(effect) }
                        VStack(spacing: MB.Space.s) { choices(effect) }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .task(id: count) { effect = store.engine?.layoffEffect(companyID: companyID, count: count) }
    }

    @ViewBuilder private func choices(_ effect: StaffProfile.LayoffEffect) -> some View {
        Button { onClose() } label: { Text(effect.people.count == 1 ? "Keep them" : "Keep them all").frame(maxWidth: .infinity) }
            .buttonStyle(MBPrimaryButtonStyle(size: .large))
            .accessibilityIdentifier("team-layoff-keep")
        MBConfirmButton(title: Self.letGoTitle(effect.people.count), doneTitle: "Laid off", tone: .danger, identifier: "team-layoff-hold") { layOff() }
    }

    private func row(_ p: StaffProfile.LayoffPerson, _ currency: Currency) -> some View {
        HStack(spacing: MB.Space.m) {
            MBPortrait(face: p.faceKey.map { MBArtKey.face($0) }, name: p.name, mood: nil, size: .m, label: p.name, ring: .none)
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text(p.name.split(separator: " ").first.map(String.init) ?? p.name).mbText(.name)
                Text("\(WorkerProfileSummary.skillText(p.skillStars)) skill, \(Self.timeHere(p.weeksHere))").mbText(.caption, color: MB.inkSoft)
            }
            Spacer(minLength: MB.Space.s)
            VStack(alignment: .trailing, spacing: MB.Space.xxs) {
                Text("\u{2212}\(currency.compact(p.savesPerMonth))").mbText(.rowFigure, color: MB.gain)
                Text("a month").mbText(.caption, color: MB.inkSoft)
            }
        }
        .padding(.vertical, MB.Space.m)
        .accessibilityElement(children: .combine)
    }

    private func totals(_ effect: StaffProfile.LayoffEffect, _ currency: Currency) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: MB.Space.m) { figures(effect, currency) }
            VStack(alignment: .leading, spacing: MB.Space.m) { figures(effect, currency) }
        }
        .padding(MB.Space.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbFixedWell()
    }

    @ViewBuilder private func figures(_ effect: StaffProfile.LayoffEffect, _ currency: Currency) -> some View {
        figure(currency.compact(effect.savesPerMonth), "saved a month")
        figure(currency.compact(effect.severance), "to pay now")
        figure(effect.moodDrop > 0 ? "\u{2212}\(Int(effect.moodDrop.rounded()))" : "0", "team mood")
    }

    private func figure(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            Text(value).mbText(.cardFigure).lineLimit(1)
            Text(label).mbText(.caption, color: MB.inkSoft).lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func layOff() {
        let n = count
        let saved = effect?.savesPerMonth ?? 0
        let severance = effect?.severance ?? 0
        let ids = store.act { $0.layOffStaff(companyID: companyID, count: n) } ?? []
        TeamWallMemory.shared.expectLeave(companyID: companyID, ids: Set(ids))
        onClose()
        guard let currency else { return }
        let text = ids.isEmpty
            ? "No one was let go."
            : "\(ids.count) \(ids.count == 1 ? "person" : "people") let go: \(currency.amount(saved)) a month saved, severance \(currency.amount(severance)) paid. The rest are shaken."
        store.show(text, tone: ids.isEmpty ? "warn" : "n")
    }
}
