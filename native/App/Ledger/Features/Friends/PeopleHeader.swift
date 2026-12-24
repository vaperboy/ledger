import SwiftUI

struct PeopleHeader: View {
    let title: String
    var subtitle: String = ""

    var body: some View {
        HStack(spacing: MB.Space.s) {
            MBAppBack()
            VStack(alignment: .leading, spacing: 0) {
                Text(title)
                    .mbText(.momentTitle)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .accessibilityAddTraits(.isHeader)
                if !subtitle.isEmpty {
                    Text(subtitle).mbText(.caption, color: MB.inkSoft).lineLimit(1)
                }
            }
            Spacer(minLength: MB.Space.s)
            MBAppTools(place: title)
        }
        .padding(.horizontal, MB.Space.page)
        .padding(.top, MB.Space.snug)
        .padding(.bottom, MB.Space.xs)
    }
}

private struct PeoplePage<Header: View>: ViewModifier {
    let title: String
    let header: Header
    @Environment(\.mbTrail) private var trail

    func body(content: Content) -> some View {
        VStack(spacing: 0) {
            header.zIndex(1)
            content
                .environment(\.mbBack, nil)
                .contentMargins(.bottom, MB.Space.l, for: .scrollContent)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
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
