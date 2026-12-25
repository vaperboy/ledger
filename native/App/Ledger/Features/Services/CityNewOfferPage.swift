import SwiftUI
import GameCore
import Businesses
import Simulation

struct CityNewOfferPage: View {
    var companyID: Int
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online: OnlineSession?
    @Environment(\.dismiss) private var dismiss
    @State private var desk: CityServiceDesk?
    @State private var loaded = false
    @State private var picked: String?
    @State private var sells: String?
    @State private var price: Int?

    private var model: CityServicesModel { CityServicesModel.shared }

    var body: some View {
        let company: Company? = store.engine?.state.company(companyID)
        CityServiceScreen(title: "New offer", subtitle: company?.name ?? "", identifier: "service-offer-page") {
            if let desk, let company, let engine = store.engine {
                page(desk, company, engine)
            } else {
                CityServiceNote(text: loaded ? "Offers are not available right now." : "Loading.")
            }
        }
        .modifier(CompanyColours(companyID: companyID))
        .task(id: companyID) { await load() }
    }

    private func load() async {
        guard let company = store.engine?.state.company(companyID) else { return }
        desk = await model.read(online) {
            try await $0.cityServiceDesk(company: CityServiceReads.key(company.id), country: company.countryCode, city: company.cityID)
        }
        if let wanted = model.wanted, desk?.businesses.contains(where: { $0.id == wanted }) == true { picked = wanted }
        model.wanted = nil
        loaded = true
    }

    private struct Choice: Identifiable {
        var id: String
        var title: String
    }

    private func choices(_ desk: CityServiceDesk, _ engine: GameEngine) -> [Choice] {
        desk.services.map { Choice(id: "s." + $0.kind, title: $0.name) } + desk.goods.map { Choice(id: "g." + $0.id, title: engine.cityServiceGoodName($0.good)) }
    }

    @ViewBuilder private func page(_ desk: CityServiceDesk, _ company: Company, _ engine: GameEngine) -> some View {
        left(desk)
        let options: [Choice] = choices(desk, engine)
        if let first = options.first {
            let chosen: String = sells ?? first.id
            let service: CityServiceDesk.Service? = desk.services.first { "s." + $0.kind == chosen }
            let good: CityServiceDesk.Goods? = desk.goods.first { "g." + $0.id == chosen }
            let buyers: [CityServiceDesk.Business] = good.map { desk.couldUse($0) } ?? service.map { desk.couldUse(service: $0, mine: company.type) } ?? []
            if options.count > 1 {
                MBHScroll {
                    ForEach(options) { (o: Choice) in
                        MBChip(title: o.title, isSelected: o.id == chosen) {
                            sells = o.id
                            picked = nil
                            price = nil
                        }
                    }
                }
            }
            CityServiceHeading(title: "Who could use it")
            if buyers.isEmpty { CityServiceNote(text: "No business of another player can use this yet.") }
            VStack(spacing: 0) {
                ForEach(buyers.prefix(12)) { (b: CityServiceDesk.Business) in
                    buyer(b, engine)
                    MBHairline()
                }
            }
            CityServiceHeading(title: "Your offer")
            if let service { serviceOffer(service, engine) }
            if let good { goodsOffer(good, engine) }
            terms(desk, engine)
            let target: CityServiceDesk.Business? = buyers.first { $0.id == picked }
            Button("Send offer for \(CityServiceText.money(desk.fee, engine))") {
                send(company, target, service: service, good: good)
            }
            .buttonStyle(MBPrimaryButtonStyle(size: .large))
            .disabled(target == nil || desk.left == 0 || model.sending)
            .accessibilityIdentifier("service-offer-send")
        } else {
            CityServiceNote(text: "This company has nothing to offer yet. List goods on the Marketplace to offer them.")
        }
    }

    private func left(_ desk: CityServiceDesk) -> some View {
        HStack(spacing: MB.Space.m) {
            VStack(alignment: .leading, spacing: 0) {
                Text("\(desk.left) of \(desk.daily)").mbText(.bigFigure, color: MB.ink)
                Text("offers left today. Finished jobs earn more.").mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: MB.Space.s)
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(10), spacing: MB.Space.xs), count: max(1, (desk.daily + 1) / 2)), spacing: MB.Space.xs) {
                ForEach(0..<max(desk.daily, 0), id: \.self) { (i: Int) in
                    Circle().fill(i < desk.left ? MB.brass : MB.well).frame(width: 10, height: 10)
                }
            }
            .fixedSize()
            .accessibilityHidden(true)
        }
        .padding(MB.Space.l)
        .mbCard(lift: .flat)
        .accessibilityIdentifier("service-offers-left")
    }

    private func buyer(_ b: CityServiceDesk.Business, _ engine: GameEngine) -> some View {
        Button {
            MBHaptics.play(.select)
            picked = b.id
        } label: {
            HStack(spacing: MB.Space.m) {
                CityServiceTradeArt(trade: b.trade)
                VStack(alignment: .leading, spacing: 0) {
                    Text(b.name).mbText(.name, color: MB.ink).lineLimit(2)
                    Text([engine.cityServiceTradeName(b.trade), b.address].compactMap { $0 }.joined(separator: ", "))
                        .mbText(.caption, color: MB.inkSoft).lineLimit(2)
                }
                Spacer(minLength: MB.Space.s)
                MBIconView(picked == b.id ? .check : .chevron, size: MB.Icon.s, color: picked == b.id ? MB.gain : MB.inkSoft)
            }
            .frame(minHeight: MB.Space.touch)
            .padding(.vertical, MB.Space.s)
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityAddTraits(picked == b.id ? .isSelected : [])
        .accessibilityIdentifier("service-buyer")
    }

    private func serviceOffer(_ service: CityServiceDesk.Service, _ engine: GameEngine) -> some View {
        let range: ClosedRange<Int> = CityServiceText.lowest(service.market)...CityServiceText.highest(service.market)
        let asked: Int = price ?? service.market
        return VStack(alignment: .leading, spacing: MB.Space.m) {
            HStack(spacing: MB.Space.m) {
                CityServiceIcon(icon: .wrench)
                VStack(alignment: .leading, spacing: 0) {
                    Text(service.name).mbText(.bodyStrong, color: MB.ink)
                    Text("Usual price \(CityServiceText.money(service.market, engine))").mbText(.caption, color: MB.inkSoft)
                }
            }
            CityServicePriceStepper(price: Binding(get: { asked }, set: { price = $0 }), range: range,
                                    text: CityServiceText.money(asked, engine), caption: "for one job")
            HStack {
                Text("lowest \(CityServiceText.money(range.lowerBound, engine))").mbText(.micro, color: MB.inkSoft)
                Spacer()
                Text("highest \(CityServiceText.money(range.upperBound, engine))").mbText(.micro, color: MB.inkSoft)
            }
        }
        .padding(MB.Space.l)
        .mbCard(lift: .flat)
    }

    private func goodsOffer(_ good: CityServiceDesk.Goods, _ engine: GameEngine) -> some View {
        HStack(spacing: MB.Space.m) {
            CityServiceIcon(icon: .tag)
            VStack(alignment: .leading, spacing: 0) {
                Text("\(good.quantity) \u{00D7} \(engine.cityServiceGoodName(good.good))").mbText(.bodyStrong, color: MB.ink)
                Text("Your Marketplace price, \(CityServiceText.money(good.price, engine)) each").mbText(.caption, color: MB.inkSoft)
            }
            Spacer(minLength: MB.Space.s)
            Text(CityServiceText.money(good.price * good.quantity, engine)).mbText(.rowFigure, color: MB.ink)
        }
        .padding(MB.Space.l)
        .mbCard(lift: .flat)
    }

    private func terms(_ desk: CityServiceDesk, _ engine: GameEngine) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            HStack(spacing: MB.Space.m) {
                CityServiceIcon(icon: .clock)
                VStack(alignment: .leading, spacing: 0) {
                    Text("Waits " + RealTimeWords.days(3)).mbText(.bodyStrong, color: MB.ink)
                    Text("They accept, decline or let it run out").mbText(.caption, color: MB.inkSoft)
                }
            }
            MBHairline()
            HStack(spacing: MB.Space.m) {
                CityServiceIcon(icon: .tag)
                VStack(alignment: .leading, spacing: 0) {
                    Text("Costs you to send").mbText(.bodyStrong, color: MB.ink)
                    Text("Paid even if they say no").mbText(.caption, color: MB.inkSoft)
                }
                Spacer(minLength: MB.Space.s)
                Text(CityServiceText.money(desk.fee, engine)).mbText(.rowFigure, color: MB.ink)
            }
        }
        .padding(MB.Space.l)
        .mbCard(lift: .flat)
    }

    private func send(_ company: Company, _ target: CityServiceDesk.Business?, service: CityServiceDesk.Service?, good: CityServiceDesk.Goods?) {
        guard let online, let target else { return }
        let mine: String = CityServiceReads.key(company.id)
        let action: CityServiceAction
        if let good {
            action = .offerGoods(company: mine, to: target.ownerID, toCompany: target.company, listing: good.id, quantity: good.quantity)
        } else if let service {
            action = .offerService(company: mine, to: target.ownerID, toCompany: target.company, kind: service.kind, price: price ?? service.market)
        } else {
            return
        }
        Task {
            if await model.send(action, done: "Offer sent to \(target.name).", online: online, store: store) {
                picked = nil
                await load()
            }
        }
    }
}
