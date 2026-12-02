import SwiftUI

struct ThinPersonRow: View {
    @Environment(\.outsidePalette) private var P
    var name: String?
    var title: String
    var note: String = ""
    var noteTint: Color = MB.inkFaint
    var wage: String? = nil
    var cue: String? = nil
    var chevron = true
    var roleKey: String? = nil
    var face: String? = nil
    var mood: String? = nil
    var isYou = false

    static let portrait: CGFloat = 36

    var body: some View {
        HStack(spacing: MB.Space.m) {
            if isYou, let name {
                PlayerAvatar(name: name, isYou: true, size: Self.portrait)
            } else if name == nil {
                TeamInitials(name: nil, size: Self.portrait)
            } else {
                ThumbnailView(kind: .person, key: roleKey ?? title, size: Self.portrait, initials: name, face: face)
            }
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text((name ?? title).tidyText).mbText(.name, color: name == nil ? MB.inkSoft : MB.ink).lineLimit(1)
                if name != nil || !note.isEmpty { subline.lineLimit(2) }
            }
            Spacer(minLength: MB.Space.s)
            if let wage {
                Text(wage).mbText(.rowFigure, color: MB.ink).lineLimit(1).minimumScaleFactor(0.8)
            }
            if let cue { Text(cue).mbText(.body, color: MB.brass).lineLimit(1) }
            if chevron { MBIconView(.chevron, size: MB.Icon.s, color: MB.inkFaint) }
        }
        .padding(.vertical, MB.Space.m)
        .frame(maxWidth: .infinity, minHeight: 60, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private var subline: Text {
        var parts: [Text] = []
        if name == nil {
            parts.append(Text(note.tidyText).foregroundColor(noteTint.inPalette(P)))
        } else {
            parts.append(Text(title.tidyText).foregroundColor(MB.inkSoft))
            if let mood, !mood.isEmpty { parts.append(Text(mood).foregroundColor(Self.moodTint(mood))) }
            if !note.isEmpty { parts.append(Text(note.tidyText).foregroundColor(noteTint.inPalette(P))) }
        }
        var out: Text = parts.first ?? Text("")
        for p in parts.dropFirst() { out = out + Text(" \u{00B7} ").foregroundColor(MB.inkFaint) + p }
        return out.font(Font.step(.caption))
    }

    static func moodTint(_ word: String) -> Color {
        switch word {
        case "Leaving": return MB.loss
        case "Unhappy": return MB.caution
        case "Happy": return MB.gain
        default: return MB.inkSoft
        }
    }
}

struct PersonRowRule: View {
    var body: some View { Hairline().padding(.leading, ThinPersonRow.portrait + MB.Space.m) }
}

struct TeamBlock<Content: View, Trailing: View>: View {
    @Environment(\.outsidePalette) private var P
    var title: String
    @ViewBuilder var trailing: () -> Trailing
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
                Text(title).mbText(.caption, color: MB.inkFaint)
                Spacer(minLength: MB.Space.s)
                trailing()
            }
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

extension TeamBlock where Trailing == EmptyView {
    init(_ title: String, @ViewBuilder content: @escaping () -> Content) {
        self.init(title: title, trailing: { EmptyView() }, content: content)
    }
}

struct TeamHero: View {
    @Environment(\.outsidePalette) private var P
    var label: String = ""
    var value: String
    var unit: String = ""
    var context: String = ""
    var contextTint: Color? = nil
    var valueTint: Color? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            if !label.isEmpty { Text(label).mbText(.caption, color: MB.inkFaint) }
            HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
                Text(value.tidyText).mbText(.heroFigure, color: valueTint).lineLimit(2).minimumScaleFactor(0.8)
                if !unit.isEmpty { Text(unit.tidyText).mbText(.body, color: MB.inkSoft).lineLimit(1) }
            }
            if !context.isEmpty {
                Text(context.tidyText).mbText(.caption, color: contextTint).fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}
