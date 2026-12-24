import SwiftUI

struct ThinPersonRow: View {
    var name: String?
    var title: String
    var note: String = ""
    var noteTint: Color = MB.inkFaint
    var wage: String? = nil
    var wageNote: String? = nil
    var cue: String? = nil
    var chevron = true
    var roleKey: String? = nil
    var face: String? = nil
    var mood: String? = nil
    var isYou = false

    static let portrait: CGFloat = 36

    @Environment(\.mbPalette) private var palette

    var body: some View {
        HStack(spacing: MB.Space.m) {
            if isYou, let name {
                PlayerFace(identity: PlayerIdentity(id: name, name: name, isYou: true), size: Self.portrait)
            } else if name == nil {
                TeamInitials(name: nil, size: Self.portrait)
            } else {
                MBThumbnail(kind: .person, key: roleKey ?? title, size: Self.portrait, initials: name, face: face)
            }
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text((name ?? title)).mbText(.name, color: name == nil ? MB.inkSoft : MB.ink)
                if name != nil || !note.isEmpty { subline.lineLimit(2) }
            }
            Spacer(minLength: MB.Space.s)
            if let wage {
                VStack(alignment: .trailing, spacing: 0) {
                    Text(wage).mbText(.rowFigure, color: MB.ink).lineLimit(1).minimumScaleFactor(0.8)
                    if let wageNote { Text(wageNote).mbText(.caption, color: MB.inkFaint).lineLimit(1) }
                }
            }
            if let cue { Text(cue).mbText(.body, color: MB.brass) }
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
            parts.append(Text(note).foregroundColor(palette.onPage(noteTint)))
        } else {
            parts.append(Text(title).foregroundColor(palette.onPage(MB.inkSoft)))
            if let mood, !mood.isEmpty { parts.append(Text(mood).foregroundColor(palette.onPage(Self.moodTint(mood)))) }
            if !note.isEmpty { parts.append(Text(note).foregroundColor(palette.onPage(noteTint))) }
        }
        var out: Text = parts.first ?? Text("")
        for p in parts.dropFirst() { out = out + Text(" \u{00B7} ").foregroundColor(palette.onPage(MB.inkFaint)) + p }
        return out.font(MBFont.font(MBTextRole.caption, .large))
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
    var body: some View { MBHairline().padding(.leading, ThinPersonRow.portrait + MB.Space.m) }
}
