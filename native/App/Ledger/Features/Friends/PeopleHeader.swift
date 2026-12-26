import SwiftUI

struct PeopleHeader: View {
    let title: String
    var subtitle: String = ""

    var body: some View {
        HStack(spacing: MB.Space.s) {
            MBAppBack()
            VStack(alignment: .leading, spacing: 0) {
                Text(title)
                    .mbText(.screenTitle)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .accessibilityAddTraits(.isHeader)
                if !subtitle.isEmpty {
                    Text(subtitle).mbText(.caption, color: MB.inkSoft).lineLimit(1)
                }
            }
            Spacer(minLength: MB.Space.s)
            MBAppTools(place: title)
        }
        .mbHeaderRow()
    }
}

struct PeopleHeaderGround: View {
    @Environment(\.mbPalette) private var palette

    var body: some View {
        palette.ground.ignoresSafeArea(edges: .top)
    }
}

private struct PeoplePage<Header: View>: ViewModifier {
    let title: String
    let header: Header
    @Environment(\.mbTrail) private var trail
    @State private var scrolled = false

    func body(content: Content) -> some View {
        VStack(spacing: 0) {
            header
                .background { if scrolled { PeopleHeaderGround() } }
                .zIndex(1)
            content
                .environment(\.mbBack, nil)
                .contentMargins(.bottom, MB.Space.l, for: .scrollContent)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .onPreferenceChange(MBScrolledKey.self) { (now: Bool) in
            MainActor.assumeIsolated { scrolled = now }
        }
        .environment(\.mbTrail, trail + [title])
    }
}

extension View {
    func peoplePage<Header: View>(title: String, @ViewBuilder header: () -> Header) -> some View {
        modifier(PeoplePage(title: title, header: header())).mbAppPage()
    }

    func peoplePage<Header: View, Ground: View>(title: String, @ViewBuilder header: () -> Header, @ViewBuilder ground: () -> Ground) -> some View {
        modifier(PeoplePage(title: title, header: header())).background { ground() }.mbAppPage()
    }
}
