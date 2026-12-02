import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

enum ProfileBadge: String, CaseIterable {
    case creator = "badge.creator"
    case beta = "badge.beta"

    var title: String { self == .creator ? "Creator" : "Beta tester" }
    var symbol: String { self == .creator ? "hammer.fill" : "flask.fill" }
    var tint: Color { self == .creator ? Theme.gold : Color(hex: 0x6FC3B8) }
    var explanation: String { self == .creator ? "Given to the people who build Ledger." : "Given to players who tested Ledger before release." }

    static func ids(isAdmin: Bool, isBeta: Bool) -> [String] {
        var out: [String] = []
        if isAdmin { out.append(ProfileBadge.creator.rawValue) }
        if isBeta { out.append(ProfileBadge.beta.rawValue) }
        return out
    }

    static func exclusive(in list: [String]) -> [String] {
        ProfileBadge.allCases.map { (b: ProfileBadge) -> String in b.rawValue }.filter { (id: String) -> Bool in list.contains(id) }
    }
}

struct ProfileBadgePicture: View {
    var badge: ProfileBadge
    var size: CGFloat

    var body: some View {
        picture.frame(width: size, height: size)
    }

    @ViewBuilder private var picture: some View {
        #if canImport(UIKit)
        ArtLoaded(source: ArtIndex.url(badge.rawValue).map { ArtSource.file($0) }, size: CGSize(width: size, height: size)) { phase in
            switch phase {
            case .image(let img): img.resizable().interpolation(.high).aspectRatio(contentMode: .fit)
            case .loading: ArtPlaceholder(shape: .rounded(0.22))
            case .missing: symbol
            }
        }
        #else
        symbol
        #endif
    }

    private var symbol: some View {
        Image(systemName: badge.symbol).font(.system(size: size * 0.7, weight: .semibold)).foregroundStyle(badge.tint)
    }
}

struct ProfileBadgeMark: View {
    var badge: ProfileBadge
    @State private var open = false

    var body: some View {
        Button { MBHaptics.play(.tick); open = true } label: {
            ProfileBadgePicture(badge: badge, size: 22)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityLabel(badge.title)
        .accessibilityIdentifier(badge.rawValue)
        .mbSheet(isPresented: $open, title: "", detent: .fit) {
            VStack(spacing: MB.Space.m) {
                ProfileBadgePicture(badge: badge, size: 64)
                Text(badge.title).mbText(.cardTitle, color: MB.ink)
                Text(badge.explanation).mbText(.body, color: MB.inkSoft).multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
        }
    }
}
