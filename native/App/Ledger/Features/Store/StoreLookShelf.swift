import SwiftUI
import Simulation

enum StoreLooks {
    static var bankCards: [MBSkinItem] {
        MBSkinCatalog.cards.filter { (item: MBSkinItem) -> Bool in
            guard let c = GoldCosmetics.cosmetic(item.id) else { return false }
            return c.source != .event && c.source != .season
        }
        .sorted { (a: MBSkinItem, b: MBSkinItem) -> Bool in price(a.id) != nil && price(b.id) == nil }
    }

    static var backgrounds: [MBSkinItem] {
        MBSkinCatalog.backgrounds.filter { $0.id != MBSkinCatalog.defaultBackground.id }
            .sorted { (a: MBSkinItem, b: MBSkinItem) -> Bool in price(a.id) != nil && price(b.id) == nil }
    }

    static func price(_ id: String) -> Int? {
        guard let c = GoldCosmetics.cosmetic(id), c.source == .store else { return nil }
        return StoreRotation.price(c)
    }

    @MainActor static func how(_ id: String) -> String {
        guard let r = SeasonRewards.item(id) else { return "Not available yet" }
        return WardrobeSummary.how(r)
    }
}

struct StoreLookShelf: View {
    var tryOn: (SeasonReward) -> Void
    @State private var index = 0

    var body: some View {
        let owned: Set<String> = LookKit.ownedLooks(level: AvatarModel.shared.bestLevel)
        VStack(alignment: .leading, spacing: MB.Space.l) {
            cards(StoreLooks.bankCards, owned: owned)
            grounds(StoreLooks.backgrounds, owned: owned)
        }
        .padding(.vertical, MB.Space.l)
        .background {
            LinearGradient(colors: [MBStoreTone.navy, MBStoreTone.lookTop, MBStoreTone.navy], startPoint: .top, endPoint: .bottom)
        }
    }

    private func isOwned(_ id: String, _ owned: Set<String>) -> Bool {
        owned.contains(id) || GoldCosmetics.cosmetic(id)?.source == .free
    }

    private func heading(_ text: String) -> some View {
        Text(text).storeText(.section)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, MBStoreTone.side)
            .accessibilityAddTraits(.isHeader)
    }

    @ViewBuilder private func cards(_ items: [MBSkinItem], owned: Set<String>) -> some View {
        if !items.isEmpty {
            let at: Int = min(index, items.count - 1)
            let shown: MBSkinItem = items[at]
            VStack(alignment: .leading, spacing: MB.Space.l) {
                heading("Cards worth showing")
                fan(items, at: at)
                cardFacts(shown, owned: isOwned(shown.id, owned))
            }
        }
    }

    private func fan(_ items: [MBSkinItem], at: Int) -> some View {
        ZStack {
            MBStoreRays(color: MBStoreTone.lookRay, size: 420, strength: 0.35)
            if items.count > 2 { side(items, (at + items.count - 1) % items.count, angle: -14, x: -78) }
            if items.count > 1 { side(items, (at + 1) % items.count, angle: 14, x: 78) }
            Button { open(items[at].id) } label: {
                BankCardFace(cardID: items[at].id, balance: "", digits: "", width: 200)
                    .mbDrop(0.45, radius: 16, y: 10)
            }
            .buttonStyle(MBPressStyle())
            .accessibilityLabel(items[at].title + " bank card")
            .accessibilityHint("Opens a preview")
            .accessibilityIdentifier("skin-" + items[at].id)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 172)
        .clipped()
        .gesture(DragGesture(minimumDistance: 24).onEnded { (value: DragGesture.Value) in
            guard abs(value.translation.width) > abs(value.translation.height) else { return }
            let step: Int = value.translation.width < 0 ? 1 : items.count - 1
            MBHaptics.play(.select)
            withAnimation(MBMotion.enter) { index = (at + step) % items.count }
        })
    }

    private func side(_ items: [MBSkinItem], _ i: Int, angle: Double, x: CGFloat) -> some View {
        Button { MBHaptics.play(.select); withAnimation(MBMotion.enter) { index = i } } label: {
            BankCardFace(cardID: items[i].id, balance: "", digits: "", width: 150)
        }
        .buttonStyle(MBPressStyle())
        .rotationEffect(.degrees(angle))
        .offset(x: x, y: 14)
        .accessibilityLabel("Show the " + items[i].title + " bank card")
    }

    private func cardFacts(_ item: MBSkinItem, owned: Bool) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: MB.Space.l) {
                cardName(item)
                Spacer(minLength: MB.Space.s)
                cardAction(item, owned: owned)
            }
            VStack(alignment: .leading, spacing: MB.Space.s) {
                cardName(item)
                cardAction(item, owned: owned)
            }
        }
        .padding(.horizontal, MBStoreTone.side)
    }

    private func cardName(_ item: MBSkinItem) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            Text(item.title).storeText(.button)
            Text(item.rarity.title).storeText(.body, item.rarity.color)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder private func cardAction(_ item: MBSkinItem, owned: Bool) -> some View {
        if owned {
            Button("Yours") { open(item.id) }
                .buttonStyle(MBStoreQuietButtonStyle())
        } else if let price = StoreLooks.price(item.id) {
            Button { open(item.id) } label: { StoreCoinLabel(lead: "Get it for", amount: price) }
                .buttonStyle(MBStoreGoldButtonStyle(height: MB.Space.touch))
                .accessibilityIdentifier("store-card-buy")
        } else {
            Text(StoreLooks.how(item.id)).storeText(.body, MBStoreTone.gold)
                .multilineTextAlignment(.trailing)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder private func grounds(_ items: [MBSkinItem], owned: Set<String>) -> some View {
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: MB.Space.l) {
                heading("Your Home could be here")
                ScrollView(.horizontal) {
                    LazyHStack(alignment: .top, spacing: MB.Space.xl) {
                        ForEach(items) { (item: MBSkinItem) in preview(item, owned: isOwned(item.id, owned)) }
                    }
                    .padding(.horizontal, MBStoreTone.side)
                    .padding(.vertical, MB.Space.xs)
                }
                .scrollIndicators(.hidden)
            }
        }
    }

    private func preview(_ item: MBSkinItem, owned: Bool) -> some View {
        let price: Int? = StoreLooks.price(item.id)
        let note: String = owned ? "Yours" : price.map { StoreText.gold($0) } ?? StoreLooks.how(item.id)
        return Button { open(item.id) } label: {
            VStack(spacing: MB.Space.s) {
                homeFrame(item)
                Text(item.title).storeText(.body).multilineTextAlignment(.center)
                Text(note).storeText(.body, MBStoreTone.gold).multilineTextAlignment(.center)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(width: 112)
        }
        .buttonStyle(MBPressStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(item.title + " Home background, " + note)
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("skin-" + item.id)
    }

    private func homeFrame(_ item: MBSkinItem) -> some View {
        ZStack {
            if let r = SeasonRewards.item(item.id) { StorePrizeArt(reward: r, width: 112, height: 192) }
            VStack(spacing: 0) {
                Spacer().frame(height: 42)
                RoundedRectangle(cornerRadius: MB.Radius.thumb, style: .continuous)
                    .fill(MBStoreTone.ink.opacity(0.55))
                    .frame(width: 90, height: 48)
                Spacer(minLength: 0)
                MBStoreTone.navy.opacity(0.72).frame(height: 76)
            }
        }
        .frame(width: 112, height: 192)
        .storeTile(edge: MBStoreTone.ink.opacity(0.25))
    }

    private func open(_ id: String) {
        guard let r = SeasonRewards.item(id) else { return }
        MBHaptics.play(.tick)
        tryOn(r)
    }
}
