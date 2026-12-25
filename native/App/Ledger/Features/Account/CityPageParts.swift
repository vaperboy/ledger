import SwiftUI

struct CityPageBar: View {
    var title: String
    var subtitle = ""
    var back: () -> Void
    var backID = "city-page-back"

    var body: some View {
        HStack(spacing: MB.Space.s) {
            Button { MBHaptics.play(.close); back() } label: {
                MBIconView(.back, size: MB.Icon.l, color: MB.glint)
                    .frame(width: MB.Space.touch, height: MB.Space.touch)
                    .background(Circle().fill(MB.groundDeep.opacity(0.5)))
                    .contentShape(Circle())
            }
            .buttonStyle(MBTouchPressStyle(scale: 0.94))
            .accessibilityLabel("Back")
            .accessibilityIdentifier(backID)
            VStack(spacing: 0) {
                if !title.isEmpty { Text(title).mbFace(17, 650, MB.ink, .title).accessibilityAddTraits(.isHeader) }
                if !subtitle.isEmpty { Text(subtitle).mbFace(12.5, 500, MB.inkSoft) }
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            Color.clear.frame(width: MB.Space.touch, height: 1).accessibilityHidden(true)
        }
        .padding(.horizontal, MB.Space.l)
        .padding(.vertical, MB.Space.xs)
    }
}

struct CityPageHeading: View {
    var title: String
    var text = ""
    var size: CGFloat = 25

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.snug) {
            Text(title).mbFace(size, 650, MB.ink, .title)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            if !text.isEmpty { Text(text).mbFace(14.5, 500, MB.inkSoft).fixedSize(horizontal: false, vertical: true) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct CityPageRow: View {
    var icon: MBIcon? = nil
    var title: String
    var detail: String
    var chevron = false

    static let height: CGFloat = 56

    var body: some View {
        HStack(spacing: MB.Space.fieldInset) {
            if let icon { MBIconView(icon, size: MB.Icon.l, color: MB.brass).accessibilityHidden(true) }
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text(title).mbFace(15.5, 600)
                Text(detail).mbFace(13, 500, MB.inkSoft)
            }
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            if chevron { MBIconView(.chevron, size: MB.Icon.m, color: MB.inkSoft).accessibilityHidden(true) }
        }
        .padding(.vertical, MB.Space.s)
        .frame(minHeight: Self.height)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

struct TradeTilePicture: View {
    var trade: String?
    var width: CGFloat
    var height: CGFloat

    var body: some View {
        Group {
            if let trade {
                MBArt(.file("trade." + trade), contentMode: .fit)
            } else {
                MBIconView(.storefront, size: min(width, height) * 0.7, color: MB.brass)
            }
        }
        .frame(width: width, height: height)
        .accessibilityHidden(true)
    }
}
