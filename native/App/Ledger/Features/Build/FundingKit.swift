import SwiftUI
import Property

enum FundingLook {
    @MainActor static var current: PlayerLook { PlayerLook.forBackground(id: PlayerLook.equippedBackgroundID()) }
}

struct FundingPicture: View {
    var kind: String
    var height: CGFloat = 150

    var body: some View {
        MBArt(.file(FundingWords.picture(kind: kind)), contentMode: .fit)
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .clipShape(RoundedRectangle(cornerRadius: MB.Radius.stage, style: .continuous))
            .accessibilityHidden(true)
    }
}

struct FundingBar: View {
    var first: Double
    var second: Double = 0
    var firstColour: Color
    var secondColour: Color
    var height: CGFloat = 12

    var body: some View {
        let look: PlayerLook = FundingLook.current
        GeometryReader { (g: GeometryProxy) in
            HStack(spacing: 0) {
                Rectangle().fill(firstColour).frame(width: g.size.width * min(1, max(0, first)))
                Rectangle().fill(secondColour).frame(width: g.size.width * min(max(0, 1 - first), max(0, second)))
                Spacer(minLength: 0)
            }
            .background(look.line)
        }
        .frame(height: height)
        .clipShape(Capsule())
        .accessibilityHidden(true)
    }
}

struct FundingRow<Leading: View>: View {
    var title: String
    var detail: String
    var value: String = ""
    var under: String = ""
    var ruled = true
    var compact = false
    @ViewBuilder var leading: () -> Leading

    var body: some View {
        let look: PlayerLook = FundingLook.current
        VStack(spacing: 0) {
            HStack(spacing: MB.Space.m) {
                leading()
                VStack(alignment: .leading, spacing: 0) {
                    Text(title).mbText(compact ? .caption : .name, color: look.ink).fixedSize(horizontal: false, vertical: true)
                    if !detail.isEmpty { Text(detail).mbText(.caption, color: look.soft).fixedSize(horizontal: false, vertical: true) }
                }
                Spacer(minLength: MB.Space.s)
                VStack(alignment: .trailing, spacing: 0) {
                    if !value.isEmpty { Text(value).mbText(.name, color: look.ink).lineLimit(1).minimumScaleFactor(0.7) }
                    if !under.isEmpty { Text(under).mbText(.caption, color: look.soft).lineLimit(1) }
                }
            }
            .padding(.vertical, compact ? MB.Space.xs : MB.Space.s)
            .frame(maxWidth: .infinity, minHeight: compact ? 0 : MB.Space.touch)
            if ruled { Rectangle().fill(look.line).frame(height: 1) }
        }
        .accessibilityElement(children: .combine)
    }
}

struct FundingIcon: View {
    var icon: MBIcon
    var fill: Color? = nil

    var body: some View {
        let look: PlayerLook = FundingLook.current
        MBIconView(icon, size: MB.Icon.m, color: fill == nil ? look.accent : .white)
            .frame(width: 40, height: 40)
            .background(Circle().fill(fill ?? look.tile))
    }
}

struct FundingFace: View {
    var label: String
    var filled = true

    var body: some View {
        let look: PlayerLook = FundingLook.current
        Text(label)
            .mbText(.button, color: filled ? look.buttonInk : look.ink)
            .multilineTextAlignment(.center)
            .padding(.horizontal, MB.Space.l)
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(Capsule().fill(filled ? look.button : look.tile))
            .contentShape(Capsule())
    }
}

struct FundingButton: View {
    var label: String
    var filled = true
    var id: String
    var action: () -> Void
    @Environment(\.isEnabled) private var enabled

    var body: some View {
        Button {
            MBHaptics.play(.tick)
            action()
        } label: {
            FundingFace(label: label, filled: filled).opacity(enabled ? 1 : 0.45)
        }
        .buttonStyle(MBScalePressStyle(scale: 0.97))
        .accessibilityIdentifier(id)
    }
}

struct FundingHeading: View {
    var title: String
    var detail: String = ""

    var body: some View {
        let look: PlayerLook = FundingLook.current
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            Text(title).mbText(.screenTitle, color: look.ink).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
            if !detail.isEmpty { Text(detail).mbText(.body, color: look.soft).fixedSize(horizontal: false, vertical: true) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct FundingSection: View {
    var title: String
    var side: String = ""

    var body: some View {
        let look: PlayerLook = FundingLook.current
        HStack(alignment: .firstTextBaseline) {
            Text(title).mbText(.cardTitle, color: look.ink).accessibilityAddTraits(.isHeader)
            Spacer(minLength: MB.Space.s)
            if !side.isEmpty { Text(side).mbText(.caption, color: look.soft) }
        }
    }
}
