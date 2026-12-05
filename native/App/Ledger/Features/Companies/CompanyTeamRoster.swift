import SwiftUI
import UIKit
import GameCore
import Countries
import Employees
import Finance
import Businesses
import Simulation

struct TeamInitials: View {
    var name: String?
    var size: CGFloat = 42
    @Environment(\.dynamicTypeSize) private var type

    private var grown: CGFloat {
        let traits = UITraitCollection(preferredContentSizeCategory: UIContentSizeCategory(type))
        return max(size, UIFontMetrics(forTextStyle: .title3).scaledValue(for: size, compatibleWith: traits))
    }

    private var letters: String {
        guard let name else { return "" }
        let parts: [Substring] = name.split(separator: " ")
        let first: String = parts.first.map { String($0.prefix(1)) } ?? ""
        let last: String = parts.count > 1 ? (parts.last.map { String($0.prefix(1)) } ?? "") : ""
        return (first + last).uppercased()
    }

    var body: some View {
        if name == nil {
            MBIconView(.plus, size: MB.Icon.m, color: MB.inkSoft).frame(width: size, height: size).mbWell(radius: MB.Radius.control)
        } else {
            let mark = Text(letters).font(MBFont.custom(size: size * 0.38, weight: 600, figure: false, relativeTo: .title3, type: type)).foregroundStyle(MB.brass)
            Canvas { context, canvas in
                context.fill(Path(ellipseIn: CGRect(origin: .zero, size: canvas)), with: .color(MB.brassWash))
                context.draw(mark, at: CGPoint(x: canvas.width / 2, y: canvas.height / 2))
            }
            .frame(width: grown, height: grown)
            .accessibilityHidden(true)
        }
    }
}

struct PersonCard: View {
    var name: String?
    var role: String
    var scope: String
    var note: String = ""
    var noteTint: Color = MB.inkFaint
    var wage: String? = nil
    var chevron = true
    var roleKey: String? = nil
    var face: String? = nil

    init(row: ManagementRow, chevron: Bool = true) {
        self.name = row.name; self.role = row.role; self.scope = row.scope
        self.note = row.line; self.noteTint = row.lineTint; self.wage = row.wage; self.chevron = chevron
        self.face = row.face
    }

    init(name: String?, role: String, scope: String, note: String = "", noteTint: Color = MB.inkFaint, wage: String? = nil, chevron: Bool = true, roleKey: String? = nil, face: String? = nil) {
        self.name = name; self.role = role; self.scope = scope
        self.note = note; self.noteTint = noteTint; self.wage = wage; self.chevron = chevron; self.roleKey = roleKey
        self.face = face
    }

    @ViewBuilder private var portrait: some View {
        if name == nil {
            TeamInitials(name: nil)
        } else {
            MBThumbnail(kind: .person, key: roleKey ?? role, size: 42, initials: name, face: face)
        }
    }

    var body: some View {
        HStack(alignment: .center, spacing: MB.Space.m) {
            portrait
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text((name ?? "Vacant")).mbText(.name, color: name == nil ? MB.inkSoft : MB.ink)
                Text((role + " \u{00B7} " + scope)).mbText(.caption, color: MB.inkSoft)
                if !note.isEmpty {
                    Text(note).mbText(.caption, color: noteTint)
                        .fixedSize(horizontal: false, vertical: true).multilineTextAlignment(.leading)
                }
            }
            Spacer(minLength: MB.Space.s)
            if let wage {
                VStack(alignment: .trailing, spacing: 0) {
                    Text(wage).mbText(.rowFigure, color: MB.ink).lineLimit(1)
                    Text("a month").mbText(.caption, color: MB.inkFaint)
                }
            }
            if chevron { MBIconView(.chevron, size: MB.Icon.s, color: MB.inkFaint) }
        }
        .padding(.vertical, MB.Space.m)
        .frame(maxWidth: .infinity, minHeight: 60, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

struct TeamGroup<Content: View, Trailing: View>: View {
    var title: String
    @ViewBuilder var trailing: () -> Trailing
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            HStack(alignment: .firstTextBaseline) {
                Text(title).mbText(.caption, color: MB.inkSoft)
                Spacer(minLength: MB.Space.s)
                trailing()
            }
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
extension TeamGroup where Trailing == EmptyView {
    init(_ title: String, @ViewBuilder content: @escaping () -> Content) {
        self.init(title: title, trailing: { EmptyView() }, content: content)
    }
}

struct TeamAction: View {
    var title: String
    var action: () -> Void

    var body: some View {
        Button {
            MBHaptics.play(.tick)
            action()
        } label: {
            Text(title)
        }
        .buttonStyle(MBSecondaryButtonStyle(size: .small))
    }
}

struct TeamSlotsSummary: ScreenSummary {
    struct Slot: Equatable, Sendable {
        var id: String
        var title: String
        var scope: String
        var line: String
        var personID: Int?
        var name: String?
        var face: String?
        var wage: Double
    }

    var slots: [Slot]
    var currency: Currency
}

struct CompanyTeamRoster: View {
    @Environment(GameStore.self) var store
    var engine: GameEngine
    var company: Company
    @State private var openSlot: SlotRef?
    @State private var candidates: [String: [Int]] = [:]

    struct SlotRef: Identifiable { var id: String }

    var body: some View {
        let cid: Int = company.id
        let summary: TeamSlotsSummary? = store.summary("slots.\(cid)") { (e: GameEngine) -> TeamSlotsSummary in
            let co: Company = e.state.company(cid) ?? company
            let cur: Currency = e.currency(for: co)
            let slots: [TeamSlotsSummary.Slot] = e.teamSlots(companyID: cid).map { (slot: ManagerModel.TeamSlot) -> TeamSlotsSummary.Slot in
                let person: Person? = slot.personID.flatMap { e.state.people[$0] }
                return TeamSlotsSummary.Slot(id: slot.id, title: slot.title, scope: TeamSlotSheet.scope(slot, company: co), line: TeamSlotSheet.line(slot, person: person),
                                             personID: slot.personID, name: person?.name, face: person?.faceKey, wage: slot.monthlyWage)
            }
            return TeamSlotsSummary(slots: slots, currency: cur)
        }
        if let summary, !CompanyManagement.showsRoster(company), !summary.slots.isEmpty {
            let open: Int = summary.slots.filter { $0.personID == nil }.count
            VStack(alignment: .leading, spacing: MB.Space.s) {
                HStack {
                    Text("Management").mbText(.cardTitle)
                    Spacer(minLength: MB.Space.s)
                    Text(open > 0 ? "\(open) vacant" : "All filled").mbText(.caption, color: open > 0 ? MB.caution : MB.inkFaint)
                }
                ForEach(summary.slots, id: \.id) { (slot: TeamSlotsSummary.Slot) in
                    Button { openSlot = SlotRef(id: slot.id) } label: {
                        MBRow(title: slot.name ?? "Vacant", subtitle: "\(slot.title) \u{00B7} \(slot.scope)\n\(slot.line)", chevron: true,
                              leading: { SeatPortrait(personID: slot.personID, face: slot.face, mood: nil, size: .s) },
                              trailing: { if slot.personID != nil { MBMoney(amount: slot.wage, currency: summary.currency, role: .rowFigure, kind: .cost) } })
                    }
                    .buttonStyle(MBRowButtonStyle())
                }
            }
            .padding(MB.Space.l)
            .mbCard()
            .mbSheet(item: $openSlot, title: { _ in "Management post" }, detent: .full) { ref in
                TeamSlotSheet(companyID: company.id, slotID: ref.id, candidates: Binding(get: { candidates[ref.id] ?? [] }, set: { candidates[ref.id] = $0 }))
                    .environment(store)
            }
        }
    }
}

struct TeamSlotSummary: ScreenSummary {
    var exists: Bool
    var title: String
    var scope: String
    var detail: String
    var personID: Int?
    var name: String
    var firstName: String
    var face: String?
    var wage: Double
    var since: Int
    var key: String
    var regionalID: Int?
    var budget: Int
    var currency: Currency
    var fee: Double
}

struct TeamSlotSheet: View {
    @Environment(GameStore.self) var store
    var companyID: Int
    var slotID: String
    @Binding var candidates: [Int]

    static func scope(_ slot: ManagerModel.TeamSlot, company: Company) -> String {
        switch slot.key { case "reg": return "region"; default: return "company" }
    }

    static func budget(of slot: ManagerModel.TeamSlot) -> Budget { Budget(rawValue: min(2, max(0, slot.level))) ?? .tight }

    static func row(_ slot: ManagerModel.TeamSlot, company: Company, engine: GameEngine, cur: Currency) -> ManagementRow {
        let person: Person? = slot.personID.flatMap { engine.state.people[$0] }
        return ManagementRow(name: person?.name, role: slot.title, scope: scope(slot, company: company), line: line(slot, person: person),
                             wage: person == nil ? nil : cur.short(slot.monthlyWage), face: person?.faceKey)
    }

    static func line(_ slot: ManagerModel.TeamSlot, person: Person?) -> String {
        if person == nil { return slot.detail }
        if slot.key == "ceo" { return "Budget \u{00B7} " + budget(of: slot).title }
        return "Since \(GameCalendar.dateString(week: slot.since, dayOffset: 0))"
    }

    var body: some View {
        let cid: Int = companyID
        let sid: String = slotID
        let s: TeamSlotSummary? = store.summary("slot.\(cid).\(sid)") { (e: GameEngine) -> TeamSlotSummary in
            guard let co = e.state.company(cid), let slot = e.teamSlots(companyID: cid).first(where: { $0.id == sid }) else {
                return TeamSlotSummary(exists: false, title: "", scope: "", detail: "", personID: nil, name: "", firstName: "", face: nil, wage: 0, since: 0, key: "", regionalID: nil, budget: 0,
                                       currency: e.homeCurrency, fee: 0)
            }
            let cur: Currency = e.currency(for: co)
            let p: Person? = slot.personID.flatMap { e.state.people[$0] }
            return TeamSlotSummary(exists: true, title: slot.title, scope: Self.scope(slot, company: co), detail: slot.detail, personID: slot.personID, name: p?.name ?? "",
                                   firstName: p?.name.split(separator: " ").first.map(String.init) ?? "them", face: p?.faceKey, wage: slot.monthlyWage,
                                   since: slot.since, key: slot.key, regionalID: slot.regionalID, budget: Self.budget(of: slot).rawValue, currency: cur, fee: ManagerModel.searchFee(currency: cur))
        }
        VStack(alignment: .leading, spacing: MB.Space.l) {
            if let s, s.exists {
                head(s)
                if s.personID != nil { filled(s) } else { vacant(s) }
            } else {
                MBEmptyState.nothingFound(title: "This post no longer exists.", action: nil)
            }
        }
        .mbSheetTitle("Management post")
    }

    private func head(_ s: TeamSlotSummary) -> some View {
        VStack(spacing: MB.Space.xs) {
            SeatPortrait(personID: s.personID, face: s.face, mood: nil, size: .l)
            Text(s.personID == nil ? "Vacant" : s.name).mbText(.screenTitle)
            Text("\(s.title) \u{00B7} \(s.scope)").mbText(.caption)
            if s.personID != nil { MBMoney(amount: s.wage, currency: s.currency, role: .cardFigure, kind: .cost) }
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder private func filled(_ s: TeamSlotSummary) -> some View {
        let cid: Int = companyID
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("In the post since \(GameCalendar.dateString(week: s.since, dayOffset: 0)).").mbText(.caption)
            Text(s.detail).mbText(.caption)
        }
        if s.key == "ceo" {
            let name: String = s.name
            MBSlider(value: Binding<Double>(get: { Double(s.budget) }, set: { (v: Double) in
                guard let b = Budget(rawValue: Int(v.rounded())), b.rawValue != s.budget else { return }
                _ = store.settle(store.act { $0.setTeamBudget(companyID: cid, budget: b) }, "\(name): budget \(b.title.lowercased()).", same: "That budget is set already.")
            }), range: 0...2, step: 1, marks: [MBSliderMark(value: 0, label: "Tight"), MBSliderMark(value: 1, label: "Normal"), MBSliderMark(value: 2, label: "Free")], label: "Budget")
        }
        MBHoldButton(title: "Hold to let \(s.firstName) go", doneTitle: "Let go", tone: .danger) {
            let ok: Bool = store.act { $0.releaseTeam(companyID: cid, key: s.key, regionalID: s.regionalID) } ?? false
            if let gone = s.personID { TeamWallMemory.shared.expectLeave(companyID: cid, ids: [gone]) }
            MBHaptics.play(.refuse)
            store.show(ok ? "\(s.name) has left. Severance is paid." : "They had already left.", tone: ok ? "n" : "warn")
        }
    }

    @ViewBuilder private func vacant(_ s: TeamSlotSummary) -> some View {
        let cid: Int = companyID
        let fee: String = s.currency.short(s.fee)
        Text(s.detail).mbText(.body, color: MB.inkSoft)
        MBHoldButton(title: candidates.isEmpty ? "Hold to search \u{00B7} \(fee)" : "Hold to search again \u{00B7} \(fee)", doneTitle: "Searched", tone: .gold, duration: 0.8) {
            if let list = store.act({ $0.searchTeam(companyID: cid, key: s.key) }) ?? nil {
                candidates = list.map { $0.id }
                store.show((list.isEmpty ? "The search found no one." : "\(list.count) candidates found.") + " Search paid: \(fee).", tone: list.isEmpty ? "warn" : "n")
            } else {
                MBHaptics.play(.refuse)
                store.show("Not enough cash for the search (\(fee)).", tone: "warn")
            }
        }
        if let e = store.engine, let co = e.state.company(cid) {
            let cur: Currency = e.currency(for: co)
            let people: [Person] = candidates.compactMap { e.state.people[$0] }.filter { $0.employerID == 0 }
            CandidateHireList(people: people, emptyText: candidates.isEmpty ? "Run a search to see candidates." : "Everyone on the shortlist has taken another job. Search again.") { p in
                let request = HireRequest(post: .team(key: s.key), companyID: cid, personID: p.id, roleTitle: s.title, joinsInPlace: true, onHired: { candidates = [] })
                CandidateHireRow(person: p, currency: cur, subtitle: CandidateClaims.line(e, p), market: e.goingRate(for: .team(key: s.key), companyID: cid), request: request)
            }
        }
    }
}
