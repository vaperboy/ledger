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
    static func firstProblem(_ m: StaffMember) -> String? { list(m).first { !$0.hasSuffix("warning") && !$0.hasSuffix("warnings") } }
}

enum MoodScale {
    static func value(_ word: String) -> Double? {
        switch word {
        case "Happy": return 0.9
        case "Content": return 0.7
        case "Mixed": return 0.45
        case "Unhappy": return 0.2
        case "Leaving": return 0.1
        default: return nil
        }
    }
}

extension Optional: ScreenSummary where Wrapped: ScreenSummary {}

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
    var wagesLine: String
    var manager: Face?
    var toCheck: [Face]
    var everyone: [Face]
    var groups: [RoleGroup]
    var hireBlock: String?
    var placesLine: String
    var perksOn: Int
    var perksMonthly: Double
    var canLayOff: Bool
    var layoffCounts: [Int]

    static func make(_ e: GameEngine, companyID: Int) -> TeamWallSummary? {
        guard let co = e.state.company(companyID) else { return nil }
        let cur = e.currency(for: co)
        let metrics = e.teamMetrics(companyID: companyID)
        let faces: [Face] = co.staff.map { m in
            let person = e.state.people[m.id]
            let name = person?.name ?? roleLabel(m.role)
            let profile = e.workerProfile(companyID: companyID, employeeID: m.id)
            return Face(id: m.id, name: name, firstName: name.split(separator: " ").first.map(String.init) ?? name, role: m.role,
                        roleName: profile?.roleName ?? roleLabel(m.role), face: person?.faceKey, mood: MoodScale.value(profile?.mood ?? ""),
                        moodWord: profile?.mood ?? "", monthlyWage: m.monthlyWage, onNotice: m.noticeWeeks > 0, issue: StaffIssue.firstProblem(m))
        }
        let ordered = faces.sorted { ($0.role, $0.name) < ($1.role, $1.name) }
        let everyone = ordered.filter { $0.issue == nil }
        var groups: [RoleGroup] = []
        if co.staff.count > 12 {
            groups = Dictionary(grouping: everyone, by: { $0.role }).map { key, members in
                RoleGroup(id: key, name: members.first?.roleName ?? roleLabel(key), members: members, monthlyWage: members.reduce(0) { $0 + $1.monthlyWage })
            }.sorted { $0.members.count != $1.members.count ? $0.members.count > $1.members.count : $0.name < $1.name }
        }
        var manager: Face?
        if let mid = co.managerID {
            let person = e.state.people[mid]
            let name = person?.name ?? "Manager"
            manager = Face(id: mid, name: name, firstName: name.split(separator: " ").first.map(String.init) ?? name, role: "manager", roleName: "Manager",
                           face: person?.faceKey, mood: nil, moodWord: "", monthlyWage: co.managerMonthlyWage, onNotice: false, issue: nil)
        }
        var wages = ""
        if let t = metrics, t.workers > 0 {
            wages = "Wages \(cur.tidyShort(t.grossMonthlyWages)) plus taxes and cover \u{00B7} \(Int(saturating: t.totalHoursPerWeek.rounded())) h a week"
        }
        var places = ""
        if let w = e.workplaces(companyID: companyID), let cap = w.capacity, let free = w.free {
            let taken = co.staff.isEmpty && co.managerID == nil && co.ownerHours > 0 && free < cap ? ", you work in one" : ""
            places = (free == 1 ? "1 of \(cap) places is free" : "\(free) of \(cap) places are free") + taken
        }
        let perksOn = e.staffPerkOptions.filter { e.staffPerkIsOn(companyID: companyID, perk: $0.id) }.count
        return TeamWallSummary(
            companyID: companyID, currencyCode: cur.country.currencyCode, headcount: co.staff.count, monthlyCost: metrics?.totalMonthlyCost ?? 0,
            wagesLine: wages, manager: manager, toCheck: ordered.filter { $0.issue != nil }, everyone: everyone, groups: groups,
            hireBlock: e.hireBlock(companyID: companyID), placesLine: places, perksOn: perksOn,
            perksMonthly: e.staffPerksMonthlyTotal(companyID: companyID), canLayOff: co.staff.count > 1,
            layoffCounts: [1, 2, 3, 5].filter { $0 < co.staff.count })
    }
}

@MainActor
final class TeamWallMemory {
    static let shared = TeamWallMemory()
    private var joins: [Int: Set<Int>] = [:]
    private var leaves: [Int: Set<Int>] = [:]

    func expectJoin(companyID: Int, personID: Int) { joins[companyID, default: []].insert(personID) }
    func expectLeave(companyID: Int, ids: Set<Int>) { leaves[companyID, default: []].formUnion(ids) }

    @discardableResult
    func take(companyID: Int) -> (joins: Set<Int>, leaves: Set<Int>) {
        defer { joins[companyID] = nil; leaves[companyID] = nil }
        return (joins[companyID] ?? [], leaves[companyID] ?? [])
    }
}

private extension Array {
    func chunked(_ size: Int) -> [[Element]] {
        guard size > 0 else { return [self] }
        return stride(from: 0, to: count, by: size).map { Array(self[$0..<Swift.min($0 + size, count)]) }
    }
}

struct TeamWall: View {
    @Environment(GameStore.self) var store
    @Environment(\.mbMotion) private var motion
    @Environment(\.dynamicTypeSize) private var type
    var summary: TeamWallSummary
    var onManager: () -> Void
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

    private var staffColumns: Int { type >= .accessibility1 ? 2 : 4 }
    private var groupColumns: Int { type >= .accessibility1 ? 2 : 3 }

    private var tileTransition: AnyTransition {
        if motion.reduceMotion { return .opacity }
        return .asymmetric(
            insertion: .opacity.combined(with: .offset(y: -16)).combined(with: .scale(scale: 0.8)),
            removal: .opacity.combined(with: .offset(y: 12)))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            if let wall = shown, let currency {
                HStack {
                    Text("Team").mbText(.cardTitle)
                    Spacer(minLength: 0)
                    Text("\(wall.headcount)").mbText(.caption).monospacedDigit()
                }
                if wall.headcount > 12 {
                    MBField(text: $query, message: nil)
                        .overlay(alignment: .leading) {
                            if query.isEmpty { Text("Search by name or role").mbText(.body, color: MB.inkSoft).padding(.leading, MB.Space.m).allowsHitTesting(false) }
                        }
                }
                if !query.trimmingCharacters(in: .whitespaces).isEmpty {
                    results(wall, currency)
                } else {
                    wallBody(wall, currency)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(MB.Space.l)
        .mbCard()
        .onAppear { visible = true; apply(summary, delay: 0.42) }
        .onDisappear { visible = false }
        .onChange(of: summary) { _, new in apply(new, delay: 0) }
        .onChange(of: store.workerPopup) { _, w in if w == nil { apply(summary, delay: 0.35) } }
    }

    @ViewBuilder private func results(_ wall: TeamWallSummary, _ currency: Currency) -> some View {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        let hits = (wall.toCheck + wall.everyone).filter { $0.name.lowercased().contains(q) || $0.roleName.lowercased().contains(q) }
        if hits.isEmpty {
            MBEmptyState(drawing: .nothingFound, title: "No one matches \"\(query)\"")
        } else {
            LazyVStack(spacing: 0) {
                ForEach(Array(hits.enumerated()), id: \.element.id) { n, f in
                    if n > 0 { MBHairline() }
                    Button { open(f) } label: {
                        MBRow(title: f.name, subtitle: f.roleName, leading: {
                            MBPortrait(face: f.face.map { MBArtKey.face($0) }, name: f.name, mood: f.mood, size: .s, label: f.name)
                        }, trailing: {
                            MBMoney(amount: f.monthlyWage, currency: currency, role: .rowFigure, kind: .cost)
                        })
                    }
                    .buttonStyle(MBPressStyle())
                    .accessibilityIdentifier("team-worker-\(f.id)")
                }
            }
        }
    }

    @ViewBuilder private func wallBody(_ wall: TeamWallSummary, _ currency: Currency) -> some View {
        if let m = wall.manager {
            Button(action: onManager) {
                VStack(spacing: MB.Space.xs) {
                    MBPortrait(face: m.face.map { MBArtKey.face($0) }, name: m.name, mood: nil, size: .l, label: "\(m.name), manager")
                    Text(m.name).mbText(.name)
                    Text("Manager").mbText(.caption)
                    MBMoney(amount: m.monthlyWage, currency: currency, role: .smallFigure, kind: .cost)
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(MBPressStyle())
            .accessibilityIdentifier("team-manager")
        }
        if !wall.toCheck.isEmpty {
            Text("To check \u{00B7} \(wall.toCheck.count)").mbText(.caption, color: MB.caution)
            tiles(wall.toCheck, currency)
        }
        if wall.groups.isEmpty {
            tiles(wall.everyone, currency)
        } else {
            groupRows(wall, currency)
        }
    }

    private func columns(_ n: Int) -> [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: MB.Space.s), count: n)
    }

    private func tiles(_ faces: [TeamWallSummary.Face], _ currency: Currency) -> some View {
        LazyVGrid(columns: columns(staffColumns), spacing: MB.Space.m) {
            ForEach(faces) { f in
                faceTile(f, currency)
                    .transition(tileTransition)
            }
        }
    }

    private func faceTile(_ f: TeamWallSummary.Face, _ currency: Currency) -> some View {
        let state: MBPortrait.State = leaving.contains(f.id) ? .leaving : arriving.contains(f.id) ? .new : .rest
        return Button { open(f) } label: {
            VStack(spacing: MB.Space.xxs) {
                MBPortrait(face: f.face.map { MBArtKey.face($0) }, name: f.name, mood: f.mood, size: .m, label: "\(f.name), \(f.roleName.lowercased())", state: state)
                Text(f.firstName).mbText(.caption, color: MB.ink).lineLimit(1)
                if let issue = f.issue {
                    Text(issue).mbText(.micro, color: MB.caution).lineLimit(1)
                } else {
                    MBMoney(amount: f.monthlyWage, currency: currency, role: .smallFigure, kind: .cost)
                }
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(MBPressStyle())
        .accessibilityValue(currency.tidyDisplay(f.monthlyWage))
        .accessibilityIdentifier("team-worker-\(f.id)")
    }

    private func groupRows(_ wall: TeamWallSummary, _ currency: Currency) -> some View {
        VStack(spacing: MB.Space.m) {
            ForEach(wall.groups.chunked(groupColumns), id: \.first?.id) { row in
                LazyVGrid(columns: columns(groupColumns), spacing: MB.Space.m) {
                    ForEach(row) { g in groupTile(g, currency) }
                }
                ForEach(row.filter { openGroups.contains($0.id) }) { g in
                    LazyVGrid(columns: columns(5), spacing: MB.Space.s) {
                        ForEach(Array(g.members.enumerated()), id: \.element.id) { n, f in
                            Button { open(f) } label: {
                                MBPortrait(face: f.face.map { MBArtKey.face($0) }, name: f.name, mood: f.mood, size: .s, label: "\(f.name), \(f.roleName.lowercased())")
                            }
                            .buttonStyle(MBPressStyle())
                            .mbStagger(n)
                            .accessibilityIdentifier("team-worker-\(f.id)")
                        }
                    }
                    .padding(MB.Space.s)
                    .frame(maxWidth: .infinity)
                    .mbWell()
                    .transition(.opacity)
                }
            }
        }
    }

    private func groupTile(_ g: TeamWallSummary.RoleGroup, _ currency: Currency) -> some View {
        Button {
            withAnimation(MBMotion.resolved(MBMotion.enter, motion)) {
                if openGroups.contains(g.id) { openGroups.remove(g.id) } else { openGroups.insert(g.id) }
            }
        } label: {
            VStack(spacing: MB.Space.xxs) {
                MBPortrait(face: g.members.first?.face.map { MBArtKey.face($0) }, name: g.members.first?.name ?? "", mood: nil, size: .m,
                           label: "\(g.name), \(g.members.count) people", ring: .none, count: g.members.count > 1 ? g.members.count - 1 : nil)
                Text(g.name).mbText(.caption, color: MB.ink).lineLimit(1)
                Text("\(g.members.count) people").mbText(.micro)
                MBMoney(amount: g.monthlyWage, currency: currency, role: .smallFigure, kind: .cost)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(MBPressStyle())
        .accessibilityIdentifier("team-group-\(g.id)")
    }

    private func open(_ f: TeamWallSummary.Face) {
        store.workerPopup = WorkerPopupRef(id: f.id, companyID: summary.companyID)
    }

    private func apply(_ next: TeamWallSummary, delay: Double) {
        guard shown != nil else {
            shown = next
            TeamWallMemory.shared.take(companyID: next.companyID)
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
            withAnimation(MBMotion.resolved(MBMotion.fade, motion)) { shown = next }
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
                withAnimation(MBMotion.resolved(MBMotion.fade, motion)) { _ = leaving.insert(id) }
            }
            await pause(0.3)
            withAnimation(MBMotion.resolved(MBMotion.exit, motion)) {
                shown = next
                leaving = []
            }
            if !added.isEmpty { await pause(0.35) }
        }
        if !added.isEmpty {
            arriving = added
            MBHaptics.play(.personJoin)
            MBSound.play(.personJoin)
            withAnimation(MBMotion.resolved(MBMotion.enter, motion)) { shown = next }
            await pause(0.6)
            arriving = []
        }
    }
}

struct LayoffSheet: View {
    @Environment(GameStore.self) var store
    var companyID: Int
    var counts: [Int]
    var onClose: () -> Void
    @State private var count: Int
    @State private var preview: (names: [String], savesPerMonth: Double, severance: Double)?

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

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            HStack(spacing: MB.Space.s) {
                ForEach(counts, id: \.self) { n in
                    MBChip(title: "\(n)", isSelected: n == count) { count = n }
                }
            }
            if let preview, let currency {
                Text(preview.names.joined(separator: ", ")).mbText(.caption)
                HStack(spacing: MB.Space.s) {
                    VStack(alignment: .leading, spacing: MB.Space.xxs) {
                        Text("Saves a month").mbText(.caption)
                        MBRollingFigure(value: preview.savesPerMonth, currency: currency, role: .cardFigure, kind: .amount, feedback: false)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(MB.Space.m)
                    .mbWell()
                    VStack(alignment: .leading, spacing: MB.Space.xxs) {
                        Text("Severance now").mbText(.caption)
                        MBRollingFigure(value: preview.severance, currency: currency, role: .cardFigure, kind: .cost, feedback: false)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(MB.Space.m)
                    .mbWell()
                }
                Text("The mood of the rest drops.").mbText(.caption, color: MB.caution)
            }
            MBHoldButton(title: "Hold to lay off \(count)", doneTitle: "Laid off", tone: .danger, duration: 1.1, identifier: "team-layoff-hold") { layOff() }
        }
        .task(id: count) { preview = store.engine?.layoffPreview(companyID: companyID, count: count) }
    }

    private func layOff() {
        let n = count
        let saved = preview?.savesPerMonth ?? 0
        let severance = preview?.severance ?? 0
        let ids = store.act { $0.layOffStaff(companyID: companyID, count: n) } ?? []
        TeamWallMemory.shared.expectLeave(companyID: companyID, ids: Set(ids))
        onClose()
        guard let currency else { return }
        let text = ids.isEmpty
            ? "No one was let go."
            : "\(ids.count) \(ids.count == 1 ? "person" : "people") let go: \(currency.tidyDisplay(saved)) a month saved, severance \(currency.tidyDisplay(severance)) paid. The rest are shaken."
        store.show(text, tone: ids.isEmpty ? "warn" : "n")
    }
}
