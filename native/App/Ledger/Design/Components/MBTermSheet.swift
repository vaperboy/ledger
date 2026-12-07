import SwiftUI

struct MBTerm: Identifiable, Equatable {
    var label: String
    var value: String
    var id: String { label }
}

enum MBTermStage: Equatable {
    case draft, yourTurn, waiting, countered, accepted, closed

    var pill: String {
        switch self {
        case .draft: return "Not sent"
        case .yourTurn: return "Your answer"
        case .waiting: return "Waiting"
        case .countered: return "Counter offer"
        case .accepted: return "Accepted"
        case .closed: return "Closed"
        }
    }

    var state: MBStatusPill.State {
        switch self {
        case .draft: return .closed
        case .yourTurn: return .mark
        case .waiting: return .live
        case .countered: return .tight
        case .accepted: return .ok
        case .closed: return .closed
        }
    }
}

struct MBTermSheet<Actions: View>: View {
    var heading: String
    var terms: [MBTerm]
    var stage: MBTermStage
    var next: String
    private let actions: Actions

    init(heading: String, terms: [MBTerm], stage: MBTermStage, next: String, @ViewBuilder actions: () -> Actions) {
        self.heading = heading
        self.terms = terms
        self.stage = stage
        self.next = next
        self.actions = actions()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
                Text(heading).mbText(.cardTitle, color: MB.inkBright).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: MB.Space.s)
                MBStatusPill(text: stage.pill, state: stage.state)
            }
            VStack(spacing: 0) {
                ForEach(Array(terms.enumerated()), id: \.element.id) { (n: Int, t: MBTerm) in
                    if n > 0 { MBHairline() }
                    HStack(alignment: .firstTextBaseline, spacing: MB.Space.m) {
                        Text(t.label).mbText(.body, color: MB.inkSoft)
                        Spacer(minLength: MB.Space.s)
                        Text(t.value).mbText(.bodyStrong, color: MB.ink).multilineTextAlignment(.trailing).fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.vertical, MB.Space.s)
                    .accessibilityElement(children: .combine)
                }
            }
            Text(next).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            actions
        }
        .padding(MB.Space.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
        .accessibilityElement(children: .contain)
    }
}

extension MBTermSheet where Actions == EmptyView {
    init(heading: String, terms: [MBTerm], stage: MBTermStage, next: String) {
        self.init(heading: heading, terms: terms, stage: stage, next: next, actions: { EmptyView() })
    }
}
