import SwiftUI

struct PeopleHeader: View {
    let title: String
    var subtitle: String = ""

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            HStack(spacing: MB.Space.s) {
                MBAppBack()
                Spacer(minLength: MB.Space.s)
                MBAppTools(place: title)
            }
            Text(title)
                .mbText(.storyTitle)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityAddTraits(.isHeader)
            if !subtitle.isEmpty {
                Text(subtitle).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, MB.Space.stageSide)
        .padding(.top, MB.Space.snug)
        .padding(.bottom, MB.Space.s)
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
