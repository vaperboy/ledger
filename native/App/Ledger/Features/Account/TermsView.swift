import SwiftUI

enum Terms {
    static let key = "ledger.terms.accepted"
    static var accepted: Bool { UserDefaults.standard.bool(forKey: key) }

    static func accept() {
        UserDefaults.standard.set(true, forKey: key)
    }

    static let sections: [(title: String, text: String)] = [
        ("The game", "Magnate is a simulation. Companies and money are made up, and nothing in the game is financial advice. Some companies in the city are run by the game. Rankings, races and season rewards are run by us; Apple does not sponsor them and takes no part."),
        ("Gold and purchases", "Gold buys boxes, cosmetics and in-game money. Money bought with gold stays in the game, and gold cannot be cashed out. Purchases go through the App Store, and prices are always shown before you pay. Boxes show their exact odds."),
        ("Your profile", "You have one profile: your name, photo, friends and trophies. You can play on your own as a guest, and that game stays on this phone. The shared city, trades with other players, rankings, friends, gold and the Season Pass need an account made with Sign in with Apple. Plans can be bought without one: they stay with your Apple ID and move to your account when you make it. With Sign in with Apple, one Apple ID is one account, and it keeps your profile and game safe across phones. Other players see only what your privacy setting allows. You can delete the account at any time."),
        ("Fair play", "Do not cheat, exploit bugs for gain or harass other players. Offensive names and messages are not tolerated. You can report or block any player. Accounts that break these rules can be limited or removed."),
        ("Your data", "The game stores your account and save on our server, counts which screens are used and sends crash reports. You can switch off the usage counting in Settings, Privacy and data. Free players see ads from Google."),
        ("Age", "Magnate is for players aged 18 or older. Only that confirmation is kept: no age or date of birth is asked for or stored."),
    ]
}

struct TermsView: View {
    var onAccept: () -> Void
    var close: (() -> Void)? = nil
    @State private var shown = false

    var body: some View {
        VStack(spacing: 0) {
            MBScroll {
                HStack(spacing: MB.Space.m) {
                    MBIconView(.ledgerMark, size: 28, color: MB.brass)
                        .frame(width: 44, height: 44)
                        .mbFixedWell(radius: 22)
                    Text("Before you start").mbText(.screenTitle, color: MB.ink)
                        .accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                VStack(alignment: .leading, spacing: MB.Space.m) {
                    ForEach(Array(Terms.sections.enumerated()), id: \.offset) { (i: Int, s: (title: String, text: String)) in
                        if i > 0 { MBHairline() }
                        VStack(alignment: .leading, spacing: MB.Space.xxs) {
                            Text(s.title).mbText(.name, color: MB.ink)
                            Text(s.text).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .mbCard()
                .cardIn(shown: shown)

                HStack(spacing: MB.Space.l) {
                    Link("Full terms", destination: LedgerLinks.terms).buttonStyle(MBQuietButtonStyle())
                    Link("Privacy", destination: LedgerLinks.privacy).buttonStyle(MBQuietButtonStyle())
                }
                .cardIn(shown: shown)
            }
            footer
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            if let close {
                CityPageBar(title: "", back: close, backID: "terms-close")
                    .background(MB.groundDeep.opacity(0.6))
            }
        }
        .background(MBGround().ignoresSafeArea())
        .environment(\.mbAccent, MBAccent.passport)
        .task { shown = true }
    }

    private var footer: some View {
        VStack(spacing: MB.Space.s) {
            Text("By continuing you confirm you are 18 or older.")
                .mbText(.caption, color: MB.inkSoft)
                .multilineTextAlignment(.center)
            Button("Accept and continue") {
                Terms.accept()
                onAccept()
            }
            .buttonStyle(MBPrimaryButtonStyle(size: .large))
            .accessibilityIdentifier("terms-accept")
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, MB.Space.page)
        .padding(.vertical, MB.Space.s)
        .cardIn(shown: shown, delay: 0.06)
        .background { MB.groundDeep.ignoresSafeArea(edges: .bottom) }
        .overlay(alignment: .top) { MBHairline() }
    }
}
