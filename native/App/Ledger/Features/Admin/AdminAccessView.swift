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
        .accessibilityIdentifier("admin-access")
        .mbScreen(title: "Administrator access", accent: PhoneApp.admin.mbAccent)
        .mbPhoneStyle(PhoneApp.admin.mbAccent)
    }

    private var granted: some View {
        VStack(alignment: .leading, spacing: MB.Space.l) {
            HStack(spacing: MB.Space.m) {
                MBGlyphView(glyph: MBGlyph.check, size: MB.Icon.l, tint: MB.gain)
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text("This account is an administrator").mbText(.cardTitle, color: MB.ink)
                    Text("Prices, limits, grants, events, world rules, computer players and the log are in the Admin app on your phone.").mbText(.caption, color: MB.inkSoft)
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

    private var entry: some View {
        MBInfoLine("This account is not an administrator.", title: "Administrator access",
                 full: "The owner of the game makes an account an administrator on the server. Nothing typed in the app grants it.", tint: MB.inkSoft)
            .accessibilityIdentifier("admin-not-granted")
    }
}
