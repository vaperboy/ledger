import SwiftUI
import Countries

struct MBEventCard: View {
    let event: MBEvent
    let onOpen: () -> Void
    let onDismiss: () -> Void

    @Environment(GameStore.self) private var store
    @State private var drag: CGFloat = 0
    @State private var gone = false

    private var currency: Currency? { store.engine?.homeCurrency }

    private var edge: AnyShapeStyle {
        if event.family == .moneyIn, event.amount != nil, event.isLarge { return AnyShapeStyle(MB.brassEdge) }
        return AnyShapeStyle(MB.cardHair)
    }

    private var spokenLabel: String {
        var s = event.title.isEmpty ? event.text : event.title + ": " + event.text
        if let a = event.amount, let c = currency {
            s += ", " + MBMoneyFormat.parts(a, currency: c, signed: true, short: false).spoken
        }
        return s
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous)
        HStack(spacing: MB.Space.gutter) {
            lead
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                if !event.title.isEmpty { Text(event.title).mbText(.name, color: MB.ink).lineLimit(2) }
                Text(event.text).mbText(.caption, color: MB.inkSoft).lineLimit(2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let a = event.amount, let c = currency {
                MBMoney(amount: a, currency: c, role: .cardFigure, kind: .change)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 84, alignment: .leading)
        .mbCard()
        .overlay(alignment: .leading) {
            Rectangle().fill(event.family.tone).frame(width: 2).padding(.vertical, MB.Space.s)
        }
        .overlay(shape.strokeBorder(edge, lineWidth: MB.Stroke.hair))
        .contentShape(shape)
        .offset(x: drag)
        .opacity(gone ? 0 : 1)
        .onTapGesture { onOpen() }
        .gesture(
            DragGesture(minimumDistance: 12)
                .onChanged { v in drag = min(0, v.translation.width) }
                .onEnded { v in
                    if v.translation.width < -80 {
                        withAnimation(MBMotion.exit) { drag = -400; gone = true }
                        Task {
                            await Motion.sleep(0.3)
                            onDismiss()
                        }
                    } else {
                        withAnimation(MBMotion.release) { drag = 0 }
                    }
                }
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spokenLabel)
        .accessibilityAddTraits(.isButton)
    }

    @ViewBuilder
    private var lead: some View {
        if event.face != nil {
            MBPortrait(face: event.face, mood: nil, size: .m, label: event.title)
        } else if event.crest != nil {
            MBCrestWell(art: event.crest, size: .s44, label: event.title)
        } else {
            MBIconView(event.family.glyph, size: 20, color: event.family.tone)
                .frame(width: 44, height: 44)
                .background(Circle().fill(MB.well))
                .overlay(Circle().strokeBorder(MB.hairFaint, lineWidth: 1))
        }
    }
}
