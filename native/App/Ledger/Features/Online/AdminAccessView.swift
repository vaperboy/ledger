import SwiftUI

struct AdminAccessView: View {
    @Environment(OnlineSession.self) private var online
    @EnvironmentObject private var store: GameStore

    private let P: OutsidePalette = .control


    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Space.xl) {
                HStack(alignment: .center, spacing: Theme.Space.s) {
                    OutsideBack()
                    VStack(alignment: .leading, spacing: Theme.Space.xxs) {
                        Text("Administrator access").textStyle(.title, tint: P.ink).accessibilityAddTraits(.isHeader)
                        Text("One-time code").textStyle(.caption, tint: P.inkSoft)
                    }
                    Spacer(minLength: 0)
                }

                if online.isAdmin { granted } else { entry }
            }
            .padding(.horizontal, Theme.Space.page).padding(.top, Theme.Space.s).padding(.bottom, Theme.Space.xl)
            .frame(maxWidth: 560).frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden).noSidewaysDrag()
        .outsideScreen(P)
        .accessibilityIdentifier("admin-access")
    }

    /// Every administrator power lives in the Admin app on the phone.
    private var granted: some View {
        VStack(alignment: .leading, spacing: Theme.Space.l) {
            HStack(spacing: Theme.Space.m) {
                LedgerGlyph(glyph: Glyph.check, size: Theme.Icon.large, tint: P.gain)
                VStack(alignment: .leading, spacing: 2) {
                    Text("This account is an administrator").textStyle(.headline, tint: P.ink)
                    Text("Prices, limits, gift codes, grants, events, world rules and the log are in the Admin app on your phone.").textStyle(.caption, tint: P.inkSoft)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Button { MBHaptics.play(.tick); store.openApp(.admin) } label: {
                Text("Open the Admin app").font(.system(size: 17, weight: .semibold)).foregroundStyle(P.onAccent)
                    .frame(maxWidth: .infinity, minHeight: 54)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(P.accent))
            }
            .buttonStyle(PressableStyle())
            .accessibilityIdentifier("admin-open")
        }
        .padding(Theme.Space.l)
        .background(RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous).fill(P.card))
        .overlay(RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous).strokeBorder(P.line, lineWidth: 0.8))
    }

    /// Codes are typed in one place only: the Store's "Redeem gift code".
    private var entry: some View {
        InfoLine("Enter your one-time administrator code in the Store.", title: "Administrator code",
                 full: "The owner of the game gives out an administrator code. It works once. Type it in the Store under Redeem gift code, at the top of the Store page.", tint: P.inkSoft)
            .accessibilityIdentifier("admin-code-where")
    }
}
