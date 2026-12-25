import SwiftUI

struct ChooseGamePage: View {
    let offer: AccountSwitchOffer
    let account: KeptGame
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online
    @Environment(\.dynamicTypeSize) private var type
    @State private var phone: KeptGame?
    @State private var keepsAccount = true

    private static let shopRow: CGFloat = 44
    private static let chooseHeight: CGFloat = 36
    private static let ring: CGFloat = 2.5

    var body: some View {
        ZStack {
            MBAppLook.city.ground.ignoresSafeArea()
            VStack(spacing: 0) {
                CityPageBar(title: "Welcome back", back: { online.cancelAccountChoice() }, backID: "choose-game-back")
                ScrollView {
                    VStack(spacing: MB.Space.l) {
                        CityPageHeading(title: "Which game do you keep?", text: "Your account already has one. Choose which to play.")
                        cards
                        backup
                        Button { keep() } label: { Text(keepsAccount ? "Keep the account game" : "Keep this phone's game").mbFace(16, 650, MB.brassInk) }
                            .buttonStyle(MBGoldButtonStyle(height: 50))
                            .disabled(online.isLinking)
                            .accessibilityIdentifier("choose-game-keep")
                    }
                    .padding(.horizontal, MB.Space.stageSide)
                    .padding(.vertical, MB.Space.l)
                    .frame(maxWidth: 560)
                    .frame(maxWidth: .infinity)
                }
                .scrollIndicators(.hidden)
                .scrollBounceBehavior(.basedOnSize)
            }
        }
        .mbPhoneStyle(.city)
        .task { phone = KeptGame.onThisPhone(store) }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("choose-game")
    }

    private var cards: some View {
        let layout: AnyLayout = type.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: MB.Space.gutter)) : AnyLayout(HStackLayout(alignment: .top, spacing: MB.Space.gutter))
        return layout {
            card("This phone", phone, chosen: !keepsAccount, id: "choose-game-phone") { keepsAccount = false }
            card("Your account", account, chosen: keepsAccount, id: "choose-game-account") { keepsAccount = true }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func card(_ title: String, _ game: KeptGame?, chosen: Bool, id: String, choose: @escaping () -> Void) -> some View {
        let shape = RoundedRectangle(cornerRadius: MBAppLook.city.radii.card, style: .continuous)
        return Button {
            MBHaptics.play(.tick)
            MBSound.play(.select)
            withAnimation(MBMotion.fade) { choose() }
        } label: {
            VStack(alignment: .leading, spacing: MB.Space.fieldInset) {
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(title).mbFace(16, 650)
                    Text(game?.played ?? " ").mbFace(12.5, 500, MB.inkSoft)
                }
                shops(game)
                figure("Day", game?.day.map { (d: Int) -> String in String(d) } ?? "Not known")
                figure("Net worth", game?.worth ?? "Not known")
                Spacer(minLength: 0)
                Text(chosen ? "Chosen" : "Choose")
                    .mbFace(14, 650, chosen ? MB.brassInk : MB.ink)
                    .frame(maxWidth: .infinity, minHeight: Self.chooseHeight)
                    .background(Capsule().fill(chosen ? MBAppLook.city.accent : MBAppLook.city.ink.opacity(0.12)))
            }
            .padding(MB.Space.l)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(shape.fill(chosen ? MBAppLook.city.selected : MBAppLook.city.well))
            .overlay { if chosen { shape.strokeBorder(MBAppLook.city.accent, lineWidth: Self.ring) } }
            .contentShape(shape)
        }
        .buttonStyle(MBPressStyle())
        .accessibilityLabel(spoken(title, game))
        .accessibilityAddTraits(chosen ? .isSelected : [])
        .accessibilityIdentifier(id)
    }

    private func spoken(_ title: String, _ game: KeptGame?) -> String {
        guard let game else { return title }
        let names: [String] = game.shops.map { (s: AccountShop) -> String in s.name } + (game.more > 0 ? ["\(game.more) more"] : [])
        let facts: [String?] = [title, game.played, names.joined(separator: ", "), game.day.map { (d: Int) -> String in "Day \(d)" }, game.worth.map { (w: String) -> String in "Net worth \(w)" }]
        return facts.compactMap { $0 }.filter { (s: String) -> Bool in !s.isEmpty }.joined(separator: ". ")
    }

    private func shops(_ game: KeptGame?) -> some View {
        let rows: [AccountShop] = game?.shops ?? []
        return VStack(spacing: 0) {
            ForEach(0..<AccountShop.shown, id: \.self) { (i: Int) in
                MBHairline()
                HStack(spacing: MB.Space.s) {
                    if i < rows.count {
                        TradeTilePicture(trade: rows[i].trade, width: 30, height: 30)
                        Text(rows[i].name).mbFace(12.8, 600).lineLimit(2).multilineTextAlignment(.leading)
                    } else if i == 0, game != nil {
                        Text("No company yet").mbFace(12.8, 500, MB.inkSoft)
                    }
                    Spacer(minLength: 0)
                }
                .frame(minHeight: Self.shopRow)
            }
            Text(game.map { (g: KeptGame) -> String in g.more > 0 ? "and \(g.more) more" : " " } ?? " ").mbFace(12.5, 500, MB.inkSoft)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func figure(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(label).mbFace(12.5, 500, MB.inkSoft)
            Text(value).mbFace(23, 500, MB.ink, .figure).lineLimit(1).minimumScaleFactor(0.5)
        }
    }

    private var backup: some View {
        HStack(spacing: MB.Space.fieldInset) {
            MBIconView(.lock, size: MB.Icon.l, color: MB.brass).accessibilityHidden(true)
            Text("The other game is not deleted. It is kept as a backup.").mbFace(13.5, 500)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(MB.Space.l)
        .background(RoundedRectangle(cornerRadius: MB.Radius.stage, style: .continuous).fill(MBAppLook.city.surface))
        .accessibilityElement(children: .combine)
    }

    private func keep() {
        let loads: Bool = keepsAccount
        Task { await online.finishSwitch(offer, loadGame: loads, store: store) }
    }
}
