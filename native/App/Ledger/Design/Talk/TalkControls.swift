import SwiftUI
import GameCore

struct TalkBoxStyle: ButtonStyle {
    var selected: Bool

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: MB.Radius.well, style: .continuous)
        configuration.label
            .background(MBCardFill(shape: shape))
            .overlay(shape.strokeBorder(MBInk(selected ? MB.brass : MB.hairStrong), lineWidth: selected ? 1.5 : MB.Stroke.hair))
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(configuration.isPressed ? MBMotion.pressDown : MBMotion.release, value: configuration.isPressed)
            .contentShape(shape)
    }
}

struct TalkChipStyle: ButtonStyle {
    var selected: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(Capsule().fill(MBInk(selected ? MB.selectedTop : MB.well)).padding(.vertical, MB.Space.snug))
            .overlay(Capsule().strokeBorder(MBInk(selected ? MB.brass : MB.hairStrong), lineWidth: selected ? 1.5 : MB.Stroke.hair).padding(.vertical, MB.Space.snug))
            .scaleEffect(configuration.isPressed ? 0.95 : 1)
            .animation(configuration.isPressed ? MBMotion.pressDown : MBMotion.release, value: configuration.isPressed)
            .contentShape(Capsule())
    }
}

struct TalkOptionStyle: ButtonStyle {
    var positive: Bool

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous)
        configuration.label
            .background(MBCardFill(shape: shape))
            .overlay(shape.strokeBorder(MBInk(positive ? MB.brass : MB.cardHair), lineWidth: positive ? 1.5 : MB.Stroke.hair))
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(configuration.isPressed ? MBMotion.pressDown : MBMotion.release, value: configuration.isPressed)
            .contentShape(shape)
    }
}

struct TalkTermBox: View {
    let term: TalkTerm
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: MB.Space.s) {
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(term.label).mbText(.caption, color: MB.inkSoft).lineLimit(1)
                    Text(term.valueText).mbText(.bodyStrong, color: MB.ink).lineLimit(1).minimumScaleFactor(0.8)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                MBIconView(.chevron, size: MB.Icon.s, color: selected ? MB.brass : MB.inkFaint)
                    .rotationEffect(.degrees(selected ? 90 : 0))
            }
            .padding(.horizontal, MB.Space.gutter)
            .padding(.vertical, MB.Space.snug)
            .frame(maxWidth: .infinity, minHeight: MB.Space.row, alignment: .leading)
        }
        .buttonStyle(TalkBoxStyle(selected: selected))
        .accessibilityLabel("\(term.label), \(term.valueText)")
        .accessibilityHint("Shows the choices for \(term.label)")
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("talk-term-\(term.id)")
    }
}

struct TalkChipRow: View {
    let term: TalkTerm
    let onChoose: (TalkChoice) -> Void

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: MB.Space.s) {
                ForEach(term.choices) { (c: TalkChoice) in
                    let picked: Bool = c.id == term.selectedID
                    Button { onChoose(c) } label: {
                        Text(c.label)
                            .mbText(.buttonS, color: c.blockedReason != nil ? MB.inkFaint : picked ? MB.brass : MB.ink)
                            .lineLimit(1)
                            .padding(.horizontal, MB.Space.m)
                            .frame(minWidth: MB.Space.touch, minHeight: MB.Space.touch)
                    }
                    .buttonStyle(TalkChipStyle(selected: picked))
                    .opacity(c.blockedReason != nil ? 0.5 : 1)
                    .accessibilityLabel(c.label)
                    .accessibilityAddTraits(picked ? [.isButton, .isSelected] : .isButton)
                    .accessibilityIdentifier("talk-chip-\(term.id)-\(c.id)")
                }
            }
            .padding(.vertical, MB.Space.xxs)
        }
        .scrollIndicators(.hidden)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(term.label) choices")
    }
}
