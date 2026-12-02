import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

struct CompanyOtherSections: View {
    @Environment(GameStore.self) var store
    var engine: GameEngine
    var company: Company

    private struct Complaint: Identifiable {
        var id: Int
        var who: String
        var text: String
        var raw: JSONValue
    }

    private struct Folded {
        var complaint: Complaint
        var text: String
        var good: Bool
    }

    @State private var picked: [Int: Satisfaction.Answer] = [:]
    @State private var folded: [Int: Folded] = [:]

    var body: some View {
        complaints
    }

    private var complaintItems: [Complaint] {
        engine.openComplaints(companyID: company.id).map { Complaint(id: $0["id"].int, who: $0["who"].string, text: $0["t"].string, raw: $0) }
    }

    @ViewBuilder private var complaints: some View {
        let live: [Complaint] = complaintItems
        let liveIDs: Set<Int> = Set(live.map { $0.id })
        let kept: [Complaint] = folded.values.map { $0.complaint }.filter { !liveIDs.contains($0.id) }
        let all: [Complaint] = (live + kept).sorted { $0.id < $1.id }
        if !all.isEmpty {
            VStack(alignment: .leading, spacing: MB.Space.m) {
                HStack(spacing: MB.Space.s) {
                    Text("Complaints").mbText(.cardTitle)
                    MBBadge(count: live.count)
                    Spacer(minLength: 0)
                }
                Text("Answer within two weeks").mbText(.caption, color: MB.inkSoft)
                ForEach(all) { c in
                    mbFold(folded[c.id] != nil, outgoing: block(c), incoming: line(folded[c.id]))
                        .transition(.opacity)
                }
            }
            .padding(MB.Space.l)
            .frame(maxWidth: .infinity, alignment: .leading)
            .mbCard()
        }
    }

    private func block(_ c: Complaint) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            HStack(spacing: MB.Space.s) {
                MBPortrait(face: nil, name: c.who, mood: nil, size: .s, label: c.who, ring: .none)
                Text(c.who).mbText(.name)
                Spacer(minLength: 0)
            }
            Text(c.text).mbText(.body, color: MB.ink).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: MB.Space.s) {
                chip(c, .refund, "Refund", "complaint-refund")
                chip(c, .sorry, "Apologise", "complaint-apologise")
                chip(c, .ignore, "Ignore", "complaint-ignore")
            }
        }
        .padding(MB.Space.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbWell()
    }

    private func chip(_ c: Complaint, _ a: Satisfaction.Answer, _ title: String, _ identifier: String) -> some View {
        MBChip(title: title, isSelected: picked[c.id] == a) { choose(c, a) }
            .opacity(picked[c.id] != nil && picked[c.id] != a ? 0.3 : 1)
            .animation(MBMotion.fade, value: picked[c.id] == nil)
            .accessibilityIdentifier(identifier)
    }

    @ViewBuilder private func line(_ f: Folded?) -> some View {
        HStack(spacing: MB.Space.s) {
            Circle().fill((f?.good ?? true) ? MB.gain : MB.loss).frame(width: 8, height: 8)
            Text(f?.text ?? "").mbText(.body, color: MB.ink)
            Spacer(minLength: 0)
        }
        .padding(.vertical, MB.Space.s)
    }

    private func choose(_ c: Complaint, _ a: Satisfaction.Answer) {
        guard picked[c.id] == nil else { return }
        MBHaptics.play(.tick)
        withAnimation(MBMotion.fade) { picked[c.id] = a }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(150))
            let outcome: Folded = answer(c, a)
            withAnimation(MBMotion.enter) { folded[c.id] = outcome }
            try? await Task.sleep(for: .milliseconds(2500))
            withAnimation(MBMotion.exit) {
                folded.removeValue(forKey: c.id)
                picked.removeValue(forKey: c.id)
            }
        }
    }

    private func answer(_ c: Complaint, _ a: Satisfaction.Answer) -> Folded {
        let r = store.act { $0.answerComplaint(companyID: company.id, complaintID: c.raw["id"].int, answer: a) }
        switch (a, r ?? nil) {
        case (.refund, _):
            let size: MBMoneySize = .s
            MBHaptics.play(.moneyOut(size))
            MBSound.play(.coinOut(size))
            return Folded(complaint: c, text: "Refunded. The customer is satisfied.", good: true)
        case (.sorry, true?):
            MBHaptics.play(.outcomeGood)
            MBSound.play(.outcomeGood)
            return Folded(complaint: c, text: "They accepted the apology.", good: true)
        case (.sorry, _):
            MBHaptics.play(.outcomeBad)
            MBSound.play(.outcomeBad)
            return Folded(complaint: c, text: "They are still unhappy.", good: false)
        default:
            MBHaptics.play(.outcomeBad)
            MBSound.play(.outcomeBad)
            return Folded(complaint: c, text: "Ignored. Expect a bad review.", good: false)
        }
    }
}

struct ChainStaffShortages: View {
    @Environment(GameStore.self) var store
    var engine: GameEngine
    var chainID: Int

    private struct Gap: Identifiable {
        var id: String
        var storeID: Int
        var role: String
        var spareAt: Int?
    }

    private var gaps: [Gap] {
        engine.staffShortages(chainID: chainID).map { Gap(id: "\($0.storeID)-\($0.role)", storeID: $0.storeID, role: $0.role, spareAt: $0.spareAtStoreID) }
    }

    var body: some View {
        let list: [Gap] = gaps
        if !list.isEmpty {
            PageGroup(title: "Short of staff", trailing: {
                Text(list.count == 1 ? "1 place" : "\(list.count) places").mbText(.caption, color: MB.caution)
            }) {
                ForEach(list) { g in gapCard(g) }
            }
        }
    }

    private func storeName(_ id: Int) -> String { engine.state.company(id)?.name ?? "Store" }

    private func gapCard(_ g: Gap) -> some View {
        Card(padding: 12, radius: MB.Radius.well) {
            VStack(alignment: .leading, spacing: MB.Space.m) {
                HStack(spacing: MB.Space.m) {
                    MBIconView(.warning, size: MB.Icon.m, color: MB.caution).frame(width: 34, height: 34).mbWell(radius: MB.Radius.control)
                    VStack(alignment: .leading, spacing: MB.Space.xxs) {
                        Text(storeName(g.storeID)).mbText(.name)
                        Text("Needs a \(g.role)").mbText(.caption, color: MB.caution)
                    }
                    Spacer(minLength: 0)
                }
                if let from = g.spareAt {
                    MBHairline()
                    HStack(spacing: MB.Space.s) {
                        Text(storeName(from)).mbText(.caption).lineLimit(1)
                        MBIconView(.chevron, size: 11, color: MB.inkFaint)
                        Text(storeName(g.storeID)).mbText(.caption).lineLimit(1)
                        Spacer(minLength: 8)
                        Button("Move one") { move(from: from, to: g.storeID, role: g.role) }.buttonStyle(MBSecondaryButtonStyle())
                    }
                    Text("Has one spare; the worker changes store.").mbText(.caption, color: MB.inkFaint)
                } else {
                    Text("No sister store has one to spare. Hire for it.").mbText(.caption, color: MB.inkFaint)
                }
            }
        }
    }

    private func move(from: Int, to: Int, role: String) {
        if store.act({ $0.lendWorker(from: from, to: to, role: role) }) == true {
            store.show("A \(role) moved to \(engine.state.company(to)?.name ?? "the store").", tone: "good")
        } else {
            MBHaptics.play(.refuse)
            store.show("That worker could not be moved now.", tone: "warn")
        }
    }
}
