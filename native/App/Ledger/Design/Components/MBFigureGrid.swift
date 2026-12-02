import SwiftUI

struct MBFigureItem: Identifiable {
    var id: String { label }
    var label: String
    var value: String
    var note: String = ""
    var tint: Color = MB.ink
}

struct MBFigureGrid: View {
    var items: [MBFigureItem]
    var columns: Int = 3

    var body: some View {
        let count: Int = max(1, columns)
        let starts: [Int] = Array(stride(from: 0, to: items.count, by: count))
        VStack(spacing: MB.Space.m) {
            ForEach(starts, id: \.self) { (start: Int) in
                let row: [MBFigureItem] = Array(items[start..<min(start + count, items.count)])
                if start > 0 { MBHairline() }
                HStack(alignment: .top, spacing: MB.Space.m) {
                    ForEach(row) { (it: MBFigureItem) in cell(it) }
                    ForEach(0..<(count - row.count), id: \.self) { (_: Int) in Color.clear.frame(maxWidth: .infinity) }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func cell(_ it: MBFigureItem) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            Text(it.label.tidyText).mbText(.caption, color: MB.inkSoft).lineLimit(2)
            Text(it.value.tidyText).mbText(.rowFigure, color: it.tint).lineLimit(1)
            if !it.note.isEmpty { Text(it.note.tidyText).mbText(.micro, color: MB.inkFaint).fixedSize(horizontal: false, vertical: true) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

struct MBCardSection<Content: View, Trailing: View>: View {
    var title: String
    @ViewBuilder var trailing: () -> Trailing
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            HStack(alignment: .firstTextBaseline) {
                Text(title.tidyText).mbText(.overline, color: MB.inkFaint)
                Spacer(minLength: MB.Space.s)
                trailing()
            }
            .padding(.horizontal, MB.Space.xxs)
            VStack(alignment: .leading, spacing: MB.Space.s) { content() }
                .frame(maxWidth: .infinity, alignment: .leading)
                .mbCard()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

extension MBCardSection where Trailing == EmptyView {
    init(_ title: String, @ViewBuilder content: @escaping () -> Content) {
        self.init(title: title, trailing: { EmptyView() }, content: content)
    }
}

struct MBStatusDot: View {
    var text: String
    var tint: Color = MB.inkSoft

    var body: some View {
        HStack(spacing: MB.Space.xs) {
            Circle().fill(tint).frame(width: 6, height: 6)
            Text(text.tidyText).mbText(.caption, color: tint)
        }
    }
}
