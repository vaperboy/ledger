import SwiftUI
import GameCore
import Businesses
import Simulation

struct StaffingPlanSummary: ScreenSummary {
    struct Seat: Equatable, Sendable {
        var id: Int
        var face: MBArtKey?
    }

    var exists: Bool
    var companyName: String
    var rows: [StaffingPlan.Row]
    var chainID: Int?
    var hirer: String
    var seats: [String: [Seat]]
}

struct StaffingPlanView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(GameStore.self) var store
    var companyID: Int
    @State private var chainAsk: String?

    private static let maxTarget = 30.0
    private static let seatLimit = 8

    var body: some View {
        Group {
            if let s = store.summary("staffing.\(companyID)", { (e: GameEngine) -> StaffingPlanSummary in Self.build(e, companyID) }), s.exists {
                plan(s)
            } else {
                MBEmptyState(drawing: .emptyCompanyGone, title: "This company no longer exists.", actionTitle: "Back", action: { dismiss() })
                    .frame(maxWidth: .infinity, minHeight: 360)
                    .padding(.top, MB.Space.xxl)
                    .accessibilityIdentifier("empty-companyGone")
            }
        }
        .centerSheetTitle("Staffing plan")
    }

    private static func build(_ e: GameEngine, _ id: Int) -> StaffingPlanSummary {
        guard let co = e.state.company(id) else {
            return StaffingPlanSummary(exists: false, companyName: "", rows: [], chainID: nil, hirer: "", seats: [:])
        }
        let rows: [StaffingPlan.Row] = e.staffingPlan(companyID: id)
        var seats: [String: [StaffingPlanSummary.Seat]] = [:]
        for r in rows {
            seats[r.id] = co.staff.filter { (m) -> Bool in m.role == r.role }.prefix(seatLimit).map { (m) -> StaffingPlanSummary.Seat in
                StaffingPlanSummary.Seat(id: m.id, face: e.state.people[m.id]?.faceKey.map { MBArtKey.face($0) })
            }
        }
        return StaffingPlanSummary(exists: true, companyName: co.name, rows: rows, chainID: co.value("chain").isNull ? nil : co.value("chain").int,
                                   hirer: rows.first(where: { (r: StaffingPlan.Row) -> Bool in !r.hirerName.isEmpty })?.hirerName ?? "", seats: seats)
    }

    @ViewBuilder private func plan(_ s: StaffingPlanSummary) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text(s.hirer.isEmpty ? "How many people each role should have. Nobody hires for \(s.companyName) yet: you hire from the Team page."
                 : "How many people each role should have. \(s.hirer) hires towards these numbers and pays the recruiting fee.")
                .mbText(.caption).fixedSize(horizontal: false, vertical: true)
            if s.rows.isEmpty {
                Text("This business has no posts to plan.").mbText(.body, color: MB.inkSoft)
            } else {
                ForEach(s.rows, id: \.id) { (r: StaffingPlan.Row) in
                    row(r, s)
                        .padding(MB.Space.l)
                        .mbCard(lift: .flat)
                        .accessibilityIdentifier("staffing-row-" + r.id)
                }
            }
        }
    }

    private func status(_ r: StaffingPlan.Row) -> String {
        var parts: [String] = ["\(r.filled) in"]
        if r.leaving > 0 { parts.append("\(r.leaving) leaving") }
        if r.vacancies > 0 { parts.append("\(r.vacancies) open" + (r.weeksOpen > 0 ? " for \(r.weeksOpen) \(r.weeksOpen == 1 ? "week" : "weeks")" : "")) }
        return parts.joined(separator: " \u{00B7} ")
    }

    private func strip(_ r: StaffingPlan.Row, _ s: StaffingPlanSummary) -> some View {
        let faces: [StaffingPlanSummary.Seat] = s.seats[r.id] ?? []
        let total: Int = max(r.target, r.filled)
        let shown: Int = min(total, Self.seatLimit)
        return HStack(spacing: MB.Space.xs) {
            ForEach(0..<shown, id: \.self) { (n: Int) in
                if n < faces.count {
                    MBPortrait(face: faces[n].face, mood: nil, size: .xs, label: "Team member")
                        .transition(.opacity)
                } else {
                    MBPortrait.vacant(size: .xs).transition(.opacity)
                }
            }
            if total > shown { Text("+\(total - shown)").mbText(.micro) }
        }
        .animation(MBMotion.enter, value: shown)
    }

    private func row(_ r: StaffingPlan.Row, _ s: StaffingPlanSummary) -> some View {
        let isManagerPost: Bool = r.role == StaffingPlan.managerRole
        let title: String = r.seasonal ? "Seasonal \(r.roleName.lowercased()) crew" : r.roleName
        let target = Binding<Double>(get: { Double(r.target) }, set: { (v: Double) in setTarget(r, Int(v)) })
        return VStack(alignment: .leading, spacing: MB.Space.s) {
            HStack(alignment: .center, spacing: MB.Space.m) {
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(title.tidyText).mbText(.name)
                    Text(status(r)).mbText(.caption, color: r.vacancies > 0 ? MB.caution : MB.inkFaint)
                }
                Spacer(minLength: MB.Space.s)
                if isManagerPost {
                    MBStatusPill(text: r.vacancies > 0 ? "Open" : "Filled", state: r.vacancies > 0 ? .tight : .ok)
                } else {
                    MBStepper(value: target, range: 0...Self.maxTarget, label: title)
                }
            }
            strip(r, s)
            if isManagerPost {
                Text("The post is filled by \(r.hirerName.isEmpty ? "you" : r.hirerName); it is not a number to set.").mbText(.caption).fixedSize(horizontal: false, vertical: true)
            } else {
                HStack(spacing: MB.Space.m) {
                    Text(r.ownerSet ? "Set by you" : "From the trade and the work").mbText(.caption)
                    Spacer(minLength: MB.Space.s)
                    if r.ownerSet {
                        Button("Back to the usual") { resetTarget(r) }.buttonStyle(MBQuietButtonStyle())
                    }
                    if s.chainID != nil, !r.seasonal {
                        Button("Every store\u{2026}") { chainAsk = chainAsk == r.id ? nil : r.id }.buttonStyle(MBQuietButtonStyle())
                    }
                }
                if let chainID = s.chainID, chainAsk == r.id {
                    MBHoldButton(title: "Hold to set for every store", doneTitle: "Set", tone: .gold, duration: 0.8) { setChain(r, chainID) }
                        .transition(.opacity)
                }
            }
        }
        .animation(MBMotion.fade, value: chainAsk)
    }

    private func setTarget(_ r: StaffingPlan.Row, _ value: Int) {
        let ok: Bool = store.act { $0.setHeadcountTarget(companyID: companyID, role: r.role, target: value, seasonal: r.seasonal) } ?? false
        if !ok { MBHaptics.play(.refuse); store.show("That post cannot be set here.", tone: "warn") }
    }

    private func resetTarget(_ r: StaffingPlan.Row) {
        let ok: Bool = store.act { $0.resetHeadcountTarget(companyID: companyID, role: r.role, seasonal: r.seasonal) } ?? false
        if ok { store.show("Back to the usual number.", tone: "n") } else { MBHaptics.play(.refuse); store.show("That post cannot be set here.", tone: "warn") }
    }

    private func setChain(_ r: StaffingPlan.Row, _ chainID: Int) {
        let role: String = r.role
        let aim: Int = r.target
        let name: String = r.roleName.lowercased()
        let n: Int = store.act { $0.setChainHeadcountTarget(chainID: chainID, role: role, target: aim) } ?? 0
        chainAsk = nil
        store.show(n == 1 ? "1 store now aims for \(aim) \(name)." : "\(n) stores now aim for \(aim) \(name).", tone: "good")
    }
}
