import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

struct CompanyComplaints: View {
    @Environment(GameStore.self) var store
    var engine: GameEngine
    var company: Company
    var titled = true

    private struct Complaint: Identifiable {
        var id: Int
        var who: String
        var text: String
        var refund: Double
        var severity: Int
        var weeksLeft: Int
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
        engine.complaintItems(companyID: company.id).map {
            Complaint(id: $0.id, who: $0.who, text: $0.text, refund: $0.refundCost, severity: $0.severity, weeksLeft: $0.weeksLeft)
        }
    }

    @ViewBuilder private var complaints: some View {
        let live: [Complaint] = complaintItems
        let liveIDs: Set<Int> = Set(live.map { $0.id })
        let kept: [Complaint] = folded.values.map { $0.complaint }.filter { !liveIDs.contains($0.id) }
        let all: [Complaint] = (live + kept).sorted { $0.id < $1.id }
        if !all.isEmpty {
            VStack(alignment: .leading, spacing: MB.Space.l) {
                if titled {
                    HStack(spacing: MB.Space.s) {
                        Text("Complaints").mbText(.cardTitle)
                        MBBadge(count: live.count)
                        Spacer(minLength: 0)
                    }
                }
                ForEach(all) { c in
                    mbFold(folded[c.id] != nil, outgoing: block(c), incoming: line(folded[c.id]))
                        .transition(.opacity)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func block(_ c: Complaint) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            ReviewBubble(who: c.who, text: c.text)
            Text(c.who + ". " + (c.weeksLeft > 0 ? "Answer within " + c.weeksLeft.weeksText + "." : "Answer now."))
                .mbText(.caption, color: MB.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
            MBHairline().padding(.top, MB.Space.xs)
            MBRowStack {
                choice(c, .refund, "Refund them", "Reputation goes up", engine.currency(for: company).compact(c.refund), .gift, "complaint-refund")
                choice(c, .sorry, "Apologise", sorryOdds(c.severity), "Free", .team, "complaint-apologise")
                choice(c, .ignore, "Ignore", "Costs reputation", "", .back, "complaint-ignore")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func sorryOdds(_ severity: Int) -> String {
        severity <= 1 ? "They likely accept it" : (severity == 2 ? "They may accept it" : "Often not enough")
    }

    private func choice(_ c: Complaint, _ a: Satisfaction.Answer, _ title: String, _ effect: String, _ cost: String, _ icon: MBIcon, _ identifier: String) -> some View {
        Button { choose(c, a) } label: {
            MBRow(title: title, subtitle: effect, leading: { MBIconView(icon, size: MB.Icon.m, color: MB.brass) }, trailing: {
                Text(cost).mbText(.rowFigure, color: MB.ink)
            })
        }
        .buttonStyle(MBRowButtonStyle())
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
        let r = store.act { $0.answerComplaint(companyID: company.id, complaintID: c.id, answer: a) }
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

struct ReviewBubble: View {
    var who: String
    var text: String

    var body: some View {
        HStack(alignment: .bottom, spacing: MB.Space.m) {
            MBPortrait(face: nil, name: who, mood: nil, size: .m, label: who, ring: .none)
            Text(text)
                .mbText(.body, color: MB.picturePlate)
                .fixedSize(horizontal: false, vertical: true)
                .padding(MB.Space.m)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(shape.fill(MB.paper))
                .overlay(shape.strokeBorder(MB.hair, lineWidth: MB.Stroke.hair))
        }
    }

    private var shape: UnevenRoundedRectangle {
        UnevenRoundedRectangle(topLeadingRadius: MB.Radius.card, bottomLeadingRadius: MB.Radius.tick,
                               bottomTrailingRadius: MB.Radius.card, topTrailingRadius: MB.Radius.card, style: .continuous)
    }
}
