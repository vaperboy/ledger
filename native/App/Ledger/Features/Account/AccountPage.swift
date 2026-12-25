import SwiftUI
import OnlineLogic

struct AccountPage: View {
    var close: () -> Void
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online
    @State private var game: KeptGame?

    private static let picture: CGFloat = 322
    private static let overlap: CGFloat = 54
    private static let pictureShare: CGFloat = 0.38

    var body: some View {
        GeometryReader { (geo: GeometryProxy) in
            ZStack(alignment: .top) {
                MBAppLook.city.ground.ignoresSafeArea()
                ScrollView {
                    VStack(spacing: 0) {
                        city(min(Self.picture, geo.size.height * Self.pictureShare))
                        words
                            .padding(.horizontal, MB.Space.stageSide)
                            .padding(.top, -Self.overlap)
                            .padding(.bottom, MB.Space.xl)
                            .frame(maxWidth: 560)
                    }
                    .frame(maxWidth: .infinity)
                }
                .scrollIndicators(.hidden)
                .scrollBounceBehavior(.basedOnSize)
                .ignoresSafeArea(edges: .top)
                CityPageBar(title: "", back: close, backID: "account-page-close")
            }
        }
        .mbPhoneStyle(.city)
        .task { game = KeptGame.onThisPhone(store) }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("account-page")
    }

    private func city(_ height: CGFloat) -> some View {
        MBArt(.file("account.city"), anchor: .center)
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .clipped()
            .overlay {
                LinearGradient(stops: [.init(color: MB.groundDeep.opacity(0.7), location: 0), .init(color: MB.groundDeep.opacity(0.08), location: 0.34),
                                       .init(color: MBAppLook.city.ground.opacity(0), location: 0.62), .init(color: MBAppLook.city.ground, location: 1)],
                               startPoint: .top, endPoint: .bottom)
            }
            .accessibilityHidden(true)
    }

    private var words: some View {
        VStack(spacing: MB.Space.l) {
            CityPageHeading(title: "Create your account to join the city", size: 28)
            VStack(spacing: 0) {
                CityPageRow(icon: .building, title: "Buy and rent next to real players", detail: "Plots, homes and places")
                MBHairline()
                CityPageRow(icon: .trophy, title: "Friends, races and rankings", detail: "Offers and auctions too")
                MBHairline()
                CityPageRow(icon: .phone, title: "Your game follows you", detail: "Open it on a new phone")
            }
            if let game { kept(game) }
            SignInButtons(appleOnly: true, tall: true)
            if online.isLinking {
                Text("Signing in").mbFace(13, 500, MB.inkSoft)
            } else if let problem = online.problem {
                Text(problem).mbFace(13, 500, MB.inkSoft).multilineTextAlignment(.center)
                    .accessibilityIdentifier("account-page-problem")
            }
            Button { MBHaptics.play(.close); close() } label: {
                Text("Not now, keep playing alone").mbFace(14.5, 600, MB.inkSoft)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity, minHeight: MB.Space.touch)
                    .contentShape(Rectangle())
            }
            .buttonStyle(MBPressStyle())
            .accessibilityIdentifier("account-page-later")
        }
    }

    private func kept(_ game: KeptGame) -> some View {
        HStack(spacing: MB.Space.fieldInset) {
            TradeTilePicture(trade: game.shops.first?.trade, width: 44, height: 44)
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text("Your progress is kept").mbFace(15, 650)
                Text(game.line).mbFace(13, 500, MB.inkSoft)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            MBIconView(.check, size: MB.Icon.l, color: MBAppLook.city.gain).accessibilityHidden(true)
        }
        .padding(MB.Space.l)
        .background(RoundedRectangle(cornerRadius: MB.Radius.stage, style: .continuous).fill(MBAppLook.city.gain.opacity(0.13)))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("account-page-kept")
    }
}

private struct AccountPageHost: ViewModifier {
    var inCover: Bool
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online
    @Environment(PurchaseManager.self) private var purchases

    private var playsHere: Bool { store.engine != nil || store.hasSavedGame }
    private var twoGames: AccountSwitchOffer? { online.accountChoice.flatMap { (c: AccountChoice) -> AccountSwitchOffer? in c.twoGames(playsHere: playsHere) } }

    func body(content: Content) -> some View {
        let gate: AccountGate = AccountGate.shared
        let covers: Int = purchases.covers
        let shown = Binding<Bool>(
            get: { (gate.asked != nil || twoGames != nil) && PurchasePageRule.rootShows(covers: covers) != inCover },
            set: { (on: Bool) -> Void in if !on { gate.close() } })
        return content.fullScreenCover(isPresented: shown) {
            Group {
                if let offer = twoGames, let game = offer.savedGame {
                    ChooseGamePage(offer: offer, account: KeptGame.account(game))
                } else {
                    AccountPage(close: { gate.close() })
                }
            }
            .onChange(of: online.isSignedIn) { _, now in if now { gate.close() } }
            .onChange(of: online.accountChoice != nil && twoGames == nil) { _, asks in if asks { gate.close() } }
        }
    }
}

extension View {
    func accountPage(inCover: Bool = false) -> some View { modifier(AccountPageHost(inCover: inCover)) }
}
