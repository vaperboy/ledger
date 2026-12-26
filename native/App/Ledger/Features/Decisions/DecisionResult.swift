import SwiftUI
import GameCore
import Countries
import Simulation

struct DecisionResultView: View {
    let done: DecisionAnswered
    var current: DecisionPopupItem? = nil
    let button: String
    let onDone: () -> Void

    @Environment(GameStore.self) private var store

    private struct Next {
        var face: MBArtKey?
        var crest: MBArtKey?
        var sender: String
        var title: String
        var who: String
    }

    private var next: Next? {
        guard current != nil, let e = store.engine else { return nil }
        guard let item = store.decisionQueue.first(where: { $0 != current && store.isOpen($0, in: e) }) else { return nil }
        switch item {
        case .offer:
            guard let offer = e.dayOffer, let co = e.state.company(offer.companyID) else { return nil }
            return Next(face: nil, crest: nil, sender: co.name, title: offer.title, who: co.name)
        case .message(let id):
            guard let m = e.state.messages.first(where: { (x: Message) -> Bool in x.id == id }) else { return nil }
            let s = DecisionCardSummary.make(m, in: e)
            let who: String = s.role.isEmpty || s.role == s.sender ? s.sender : s.sender + ", " + s.role
            return Next(face: s.face, crest: s.crest, sender: s.sender, title: s.question, who: who)
        }
    }

    private var place: String {
        DecisionPopupCard.place(total: store.decisionTotal, left: store.decisionQueue.count - 1)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.l) {
            DecisionPicture(companyID: done.companyID)
            HStack(spacing: MB.Space.m) {
                MBIconView(.check, size: MB.Icon.l, color: done.good ? MB.gain : MB.caution)
                Text(done.title).mbText(.momentTitle).fixedSize(horizontal: false, vertical: true)
            }
            ForEach(done.lines, id: \.self) { (line: String) in
                Text(line).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            }
            if let currency = store.engine?.homeCurrency {
                VStack(spacing: 0) {
                    if abs(done.cashChange) >= 0.5 {
                        DecisionSumRow(label: done.cashChange < 0 ? "You paid" : "You got", value: currency.change(done.cashChange),
                                       color: done.cashChange < 0 ? MB.loss : MB.gain)
                        MBHairline()
                    }
                    DecisionSumRow(label: "You have now", value: currency.amount(done.cash))
                }
            }
            if let next { preview(next) }
            Button(action: onDone) {
                Text(button).frame(maxWidth: .infinity)
            }
            .buttonStyle(MBPrimaryButtonStyle(size: .large))
            .accessibilityIdentifier("decision-next")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("decision-result")
    }

    private func preview(_ next: Next) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
                Text("Next question").mbText(.cardTitle)
                if !place.isEmpty { Text(place).mbText(.caption, color: MB.inkSoft) }
            }
            HStack(spacing: MB.Space.m) {
                SenderMark(face: next.face, crest: next.crest, name: next.sender) {
                    MBIconView(.question, size: MB.Icon.l, color: MB.brass)
                }
                .frame(width: MB.Space.touch, height: MB.Space.touch)
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(next.title).mbText(.name).fixedSize(horizontal: false, vertical: true)
                    Text(next.who).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("decision-preview")
    }
}
