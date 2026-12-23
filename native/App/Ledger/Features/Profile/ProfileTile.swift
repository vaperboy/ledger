import SwiftUI

struct ProfileTile: View {
    let tone: ProfileTone
    let value: String
    let label: String
    var icon: MBIcon? = nil
    var large = false

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            if let icon {
                MBIconView(icon, size: MB.Icon.l + MB.Space.s, color: tone.ink)
                Spacer(minLength: MB.Space.s)
            }
            Text(value)
                .mbText(large ? .storyTitle : .momentTitle, color: tone.ink)
                .fixedSize(horizontal: false, vertical: true)
            Text(label)
                .mbText(.caption, color: tone.ink)
                .fixedSize(horizontal: false, vertical: true)
        }
        .multilineTextAlignment(.leading)
        .padding(MB.Space.l)
        .frame(maxWidth: .infinity, minHeight: MB.Space.stageFoot * 2, maxHeight: .infinity, alignment: .leading)
        .background { ProfileTileFill(tone: tone) }
        .contentShape(Rectangle())
    }
}

private struct ProfileTileFill: View {
    let tone: ProfileTone
    @Environment(\.mbPalette) private var palette

    var body: some View {
        RoundedRectangle(cornerRadius: palette.look.radii.control, style: .continuous).fill(tone.fill)
    }
}

private struct ProfileRise: ViewModifier {
    let index: Int
    @Environment(\.ledgerReduceMotion) private var reduceMotion
    @State private var shown = false

    func body(content: Content) -> some View {
        content
            .offset(y: shown || reduceMotion ? 0 : MB.Space.stageFoot)
            .opacity(shown ? 1 : 0)
            .onAppear {
                let wait: Double = reduceMotion ? 0 : Double(index) * MBMotion.quick / 2
                withAnimation(reduceMotion ? MBMotion.fade : MBMotion.enter.delay(wait)) { shown = true }
            }
    }
}

extension View {
    func profileRise(_ index: Int) -> some View { modifier(ProfileRise(index: index)) }
}
