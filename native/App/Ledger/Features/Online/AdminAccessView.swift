import SwiftUI

struct AdminAccessView: View {
    @Environment(OnlineSession.self) private var online
    @Environment(GameStore.self) private var store

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: MB.Space.xl) {
                if online.isAdmin { granted } else { entry }
            }
            .padding(.horizontal, MB.Space.page).padding(.top, MB.Space.s).padding(.bottom, MB.Space.xl)
            .frame(maxWidth: 560).frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden).noSidewaysDrag()
        .mbScreen(title: "Administrator access", subtitle: "One-time code", accent: PhoneApp.admin.mbAccent)
        .accessibilityIdentifier("admin-access")
    }

    /// Every administrator power lives in the Admin app on the phone.
    private var granted: some View {
        VStack(alignment: .leading, spacing: MB.Space.l) {
            HStack(spacing: MB.Space.m) {
                LedgerGlyph(glyph: Glyph.check, size: MB.Icon.l, tint: MB.gain)
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text("This account is an administrator").mbText(.cardTitle, color: MB.ink)
                    Text("Prices, limits, gift codes, grants, events, world rules and the log are in the Admin app on your phone.").mbText(.caption, color: MB.inkSoft)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Button("Open the Admin app") { store.openApp(.admin) }
                .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                .accessibilityIdentifier("admin-open")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
    }

    /// Codes are typed in one place only: the Store's "Redeem gift code".
    private var entry: some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            InfoLine("Enter your one-time administrator code in the Store.", title: "Administrator code",
                     full: "The owner of the game gives out an administrator code. It works once. Type it in the Store under Redeem gift code, at the top of the Store page.", tint: MB.inkSoft)
                .accessibilityIdentifier("admin-code-where")
            Button("Open the Store") { store.selectTab(.custom) }
                .buttonStyle(MBQuietButtonStyle())
                .accessibilityIdentifier("admin-open-store")
        }
    }
}
