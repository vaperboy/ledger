import SwiftUI
import OnlineLogic

struct AccountPage: View {
    var close: () -> Void
    @Environment(OnlineSession.self) private var online

    var body: some View {
        ZStack(alignment: .topLeading) {
            AppleStartGate(title: "Create your account to join the city",
                           text: "Trade with other players, buy on the map, join the rankings and keep your game safe. The game you have now comes with you.")
            MBRoundButton(icon: .back, label: "Back", size: 44) { MBHaptics.play(.close); close() }
                .padding(.horizontal, MB.Space.page)
                .padding(.top, MB.Space.s)
                .accessibilityIdentifier("account-page-close")
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("account-page")
        .onChange(of: online.isSignedIn) { _, now in if now { close() } }
        .onChange(of: online.accountChoice != nil) { _, choosing in if choosing { close() } }
    }
}

private struct AccountPageHost: ViewModifier {
    var inCover: Bool
    @Environment(PurchaseManager.self) private var purchases

    func body(content: Content) -> some View {
        let gate: AccountGate = AccountGate.shared
        let covers: Int = purchases.covers
        let shown = Binding<Bool>(
            get: { gate.asked != nil && PurchasePageRule.rootShows(covers: covers) != inCover },
            set: { (on: Bool) -> Void in if !on { gate.close() } })
        return content.fullScreenCover(isPresented: shown) { AccountPage(close: { gate.close() }) }
    }
}

extension View {
    func accountPage(inCover: Bool = false) -> some View { modifier(AccountPageHost(inCover: inCover)) }
}
