import SwiftUI

struct AvatarPickTile<Art: View>: View {
    var title: String
    var selected: Bool
    var locked: Bool = false
    var note: String = ""
    var identifier: String
    var action: () -> Void
    @ViewBuilder var art: () -> Art

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: MB.Radius.well, style: .continuous)
        Button(action: action) {
            VStack(spacing: MB.Space.xs) {
                art()
                    .saturation(locked ? 0 : 1)
                    .opacity(locked ? 0.5 : 1)
                    .overlay(alignment: .bottomTrailing) {
                        if locked { MBIconView(.lock, size: 14, color: MB.inkSoft).padding(MB.Space.xs) }
                    }
                Text(title).mbText(.caption, color: locked ? MB.inkFaint : MB.inkSoft).lineLimit(2)
                if !note.isEmpty { Text(note).mbText(.caption, color: MB.inkFaint).lineLimit(2).minimumScaleFactor(0.7) }
            }
            .frame(maxWidth: .infinity, minHeight: 88, alignment: .top)
            .padding(.vertical, MB.Space.xs - MB.Space.card)
            .padding(.horizontal, MB.Space.xs - MB.Space.card)
            .mbCard(radius: MB.Radius.well, lift: .flat)
            .overlay(shape.strokeBorder(selected ? MB.brassHi : Color.clear, lineWidth: 1.5))
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityLabel(title + (locked ? ", locked. " + note : ""))
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier(identifier)
    }
}

private let avatarColumns: [GridItem] = [GridItem(.adaptive(minimum: 76), spacing: MB.Space.s, alignment: .top)]
private let swatchColumns: [GridItem] = [GridItem(.adaptive(minimum: 44), spacing: MB.Space.s)]

struct AvatarPick {
    var title: String
    var owned: Bool
    var how: String
    var apply: (inout AvatarLook) -> Void
}

@MainActor
private func pick(_ item: WardrobeItem) -> AvatarPick {
    AvatarPick(title: item.title, owned: item.owned, how: item.how, apply: { (l: inout AvatarLook) in l = l.applying(item) })
}

@MainActor
private func swatchRow(_ items: [WardrobeItem], look: AvatarLook, prefix: String, onPick: @escaping (AvatarPick) -> Void) -> some View {
    LazyVGrid(columns: swatchColumns, alignment: .leading, spacing: MB.Space.s) {
        ForEach(items) { (s: WardrobeItem) in
            let on: Bool = look.applying(s) == look
            Button {
                MBHaptics.play(.select)
                onPick(pick(s))
            } label: {
                ZStack {
                    Circle().fill(MBInk(MB.well))
                    if case .swatch(let hex) = s.art { Circle().fill(MB.swatch(UInt32(truncatingIfNeeded: hex))).frame(width: 24, height: 24).opacity(s.owned ? 1 : 0.5) }
                }
                .frame(width: 36, height: 36)
                .overlay(Circle().strokeBorder(on ? MB.selectedEdge : Color.clear, lineWidth: 1.5))
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(MBPressStyle())
            .accessibilityLabel(s.title + (s.owned ? "" : ", locked"))
            .accessibilityAddTraits(on ? .isSelected : [])
            .accessibilityIdentifier(prefix + s.id)
        }
    }
}

struct AvatarFacePicker: View {
    var look: AvatarLook
    var skins: [WardrobeItem]
    var faces: [WardrobeItem]
    var onPick: (AvatarPick) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.l) {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                Text("Skin colour").mbText(.overline, color: MB.inkFaint)
                swatchRow(skins, look: look, prefix: "avatar-skin-", onPick: onPick)
            }
            VStack(alignment: .leading, spacing: MB.Space.s) {
                Text("Face").mbText(.overline, color: MB.inkFaint)
                LazyVGrid(columns: avatarColumns, spacing: MB.Space.s) {
                    ForEach(faces) { (f: WardrobeItem) in
                        AvatarPickTile(title: f.title, selected: look.applying(f) == look, locked: !f.owned, note: f.how, identifier: "avatar-face-" + f.id, action: {
                            MBHaptics.play(.select)
                            onPick(pick(f))
                        }) { if case .head(let l) = f.art { AvatarHead(look: l, size: 56) } }
                    }
                }
            }
        }
    }
}

struct AvatarHairPicker: View {
    var look: AvatarLook
    var styles: [WardrobeItem]
    var colours: [WardrobeItem]
    var onPick: (AvatarPick) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.l) {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                Text("Style").mbText(.overline, color: MB.inkFaint)
                LazyVGrid(columns: avatarColumns, spacing: MB.Space.s) {
                    ForEach(styles) { (h: WardrobeItem) in
                        AvatarPickTile(title: h.title, selected: look.applying(h) == look, locked: !h.owned, note: h.how, identifier: "avatar-hair-" + h.id, action: {
                            MBHaptics.play(.select)
                            onPick(pick(h))
                        }) { if case .head(let l) = h.art { AvatarHead(look: l, size: 56) } }
                    }
                }
            }
            VStack(alignment: .leading, spacing: MB.Space.s) {
                Text("Colour").mbText(.overline, color: MB.inkFaint)
                swatchRow(colours, look: look, prefix: "avatar-colour-", onPick: onPick)
            }
        }
    }
}

struct AvatarOutfitPicker: View {
    var look: AvatarLook
    var outfits: [WardrobeItem]
    var onPick: (AvatarPick) -> Void

    var body: some View {
        LazyVGrid(columns: avatarColumns, spacing: MB.Space.s) {
            ForEach(outfits) { (o: WardrobeItem) in
                AvatarPickTile(title: o.title, selected: look.applying(o) == look, locked: !o.owned, note: o.how, identifier: "avatar-outfit-" + o.id, action: {
                    MBHaptics.play(.select)
                    onPick(pick(o))
                }) {
                    HalfBodyAvatar(look: look.applying(o), width: 66)
                        .frame(width: 66, height: 66, alignment: .top).clipped()
                }
            }
        }
    }
}
