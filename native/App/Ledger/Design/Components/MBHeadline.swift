import SwiftUI
import Countries

struct MBHeadlineChange: Equatable {
    let text: String
    let trend: Double

    static func against(_ delta: Double, _ format: (Double) -> String, since: String) -> MBHeadlineChange {
        moved(delta, format, after: "on " + since, still: "Same as " + since)
    }

    static func moved(_ delta: Double, _ format: (Double) -> String, after: String, still: String) -> MBHeadlineChange {
        if abs(delta) < 0.5 { return MBHeadlineChange(text: still, trend: 0) }
        return MBHeadlineChange(text: (delta > 0 ? "Up " : "Down ") + format(abs(delta)) + " " + after, trend: delta)
    }
}

struct MBHeadline<Figure: View>: View {
    let label: String
    var change: MBHeadlineChange? = nil
    @ViewBuilder var figure: () -> Figure

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            Text(label).mbText(.caption, color: MB.inkSoft)
            figure()
                .lineLimit(1)
                .minimumScaleFactor(0.5)
            if let change {
                Text(change.text).mbText(.caption, color: MB.change(change.trend))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

extension MBHeadline where Figure == MBMoney {
    init(label: String, amount: Double, currency: Currency, change: MBHeadlineChange? = nil) {
        self.label = label
        self.change = change
        self.figure = { MBMoney(amount: amount, currency: currency, role: .displayFigure) }
    }
}

struct MBFigureList: View {
    let rows: [MBFigureItem]
    var more: [MBFigureItem] = []
    var identifier = ""
    @State private var open = false

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(rows.enumerated()), id: \.element.id) { (i: Int, it: MBFigureItem) in
                if i > 0 { MBHairline() }
                line(it)
            }
            if !more.isEmpty {
                if !rows.isEmpty { MBHairline() }
                Button { withAnimation(MBMotion.enter) { open.toggle() } } label: {
                    HStack(spacing: MB.Space.s) {
                        Text(open ? "Fewer figures" : "More figures").mbText(.body, color: MB.brass)
                        Spacer(minLength: MB.Space.s)
                        Text("\(more.count)").mbText(.rowFigure, color: MB.inkSoft)
                        MBIconView(.chevron, size: 13, color: MB.inkSoft)
                            .rotationEffect(.degrees(open ? 90 : 0))
                    }
                    .padding(.vertical, MB.Space.m)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityValue(open ? "Shown" : "Hidden")
                .accessibilityIdentifier(identifier.isEmpty ? "more-figures" : identifier + "-more")
                if open {
                    ForEach(more) { (it: MBFigureItem) in
                        MBHairline()
                        line(it)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard(lift: .flat)
        .modifier(MBFigureListIdentity(identifier: identifier))
    }

    private func line(_ it: MBFigureItem) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text(it.label).mbText(.body, color: MB.inkSoft)
                if !it.note.isEmpty { Text(it.note).mbText(.micro, color: MB.inkFaint).fixedSize(horizontal: false, vertical: true) }
            }
            Spacer(minLength: MB.Space.s)
            Text(it.value).mbText(.rowFigure, color: it.tint).lineLimit(1)
        }
        .padding(.vertical, MB.Space.m)
        .accessibilityElement(children: .combine)
    }
}

private struct MBFigureListIdentity: ViewModifier {
    let identifier: String

    @ViewBuilder func body(content: Content) -> some View {
        if identifier.isEmpty { content } else { content.accessibilityElement(children: .contain).accessibilityIdentifier(identifier) }
    }
}
