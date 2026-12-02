import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

struct FitMark: View {
    var fit: SupplyFit
    var showsFits = false

    var body: some View {
        switch fit {
        case .fine:
            if showsFits { MBStatusPill(text: "Fits", state: .closed) }
        case .mayFallShort:
            MBStatusPill(text: "Short", state: .tight)
        case .cannot:
            MBStatusPill(text: "Short", state: .bad)
        }
    }
}

struct SupplierCompany: Equatable {
    var name: String
    var trade: String = ""
    var city: String = ""
    var logoID: String = ""
    var owner: String = ""
    var ownerCode: String = ""
    var size: String = ""
    var staff: Int = 0
    var weeksTrading: Int = 0
    var reliability: Double? = nil
    var priceLevel: String = ""
    var isOwn: Bool = false
    var backdropID: String = ""
    var companyID: Int? = nil
    var isFill: Bool = false
    var ownerID: String = ""
    var companyKey: String = ""
    var lineName: String = ""

    var canRequestOrder: Bool { !isOwn && !isFill && !ownerID.isEmpty && !companyKey.isEmpty && UUID(uuidString: ownerID) != nil }

    var ownerRef: SupplierOwnerRef { SupplierOwnerRef(code: ownerCode, name: owner, company: name, trade: trade, city: city) }

    var tradeLine: String { [trade, city].filter { (s: String) -> Bool in !s.isEmpty }.joined(separator: " \u{00B7} ") }

    static func tradeName(_ e: GameEngine?, _ id: String) -> String { e?.data.catalog[id]?.name ?? "" }

    private static let fillBackdropIDs: [String] = SeasonRewards.all
        .filter { (r: SeasonReward) -> Bool in r.kind == .backdrop && r.fitsCompany }
        .map { (r: SeasonReward) -> String in r.id }
        .sorted()

    static func fillBackdrop(_ name: String) -> String {
        let h: Int = abs(EmblemCatalog.hash("banner" + name))
        let ids: [String] = fillBackdropIDs
        return h % 5 < 3 && !ids.isEmpty ? ids[(h / 5) % ids.count] : ""
    }

    static func from(_ o: SupplyOfferRow, engine e: GameEngine?) -> SupplierCompany {
        SupplierCompany(name: o.name, trade: tradeName(e, o.tradeID), city: o.city, logoID: o.logoID, owner: o.isOwn ? "" : o.owner, ownerCode: o.ownerCode,
                        size: o.size, staff: o.staff, weeksTrading: o.weeksTrading, reliability: o.trust, priceLevel: o.priceLevel, isOwn: o.isOwn,
                        backdropID: o.fillSlot != nil ? fillBackdrop(o.name) : o.backdropID, companyID: o.companyID, isFill: o.fillSlot != nil)
    }

    static func from(_ l: SupplyListing, engine e: GameEngine?) -> SupplierCompany {
        let cap: Int = SupplyGuards.effectiveCapacity(l)
        var logo: String = l.logoID
        var backdrop: String = l.backdropID
        if let id = l.companyID, let e {
            logo = e.companyLogoID(companyID: id)
            backdrop = e.companyBackdrop(companyID: id)
        }
        return SupplierCompany(name: l.companyName.isEmpty ? l.ownerName : l.companyName, trade: l.tradeName.isEmpty ? tradeName(e, l.tradeID) : l.tradeName,
                               city: SupplyMarketWords.place(l), logoID: logo, owner: l.ownerName, ownerCode: l.profileCode,
                               size: cap < 80 ? "Small" : cap < 240 ? "Mid-sized" : "Large", weeksTrading: l.record.weeksTrading,
                               reliability: l.record.ordersTotal == 0 ? nil : l.record.deliveredShare, priceLevel: SupplyMarketWords.price(l.priceTier),
                               isOwn: l.companyID != nil, backdropID: backdrop, companyID: l.companyID, ownerID: l.ownerID, companyKey: l.companyKey, lineName: l.lineName)
    }

    static func from(_ s: ItemModels.SupplyLine, engine e: GameEngine?) -> SupplierCompany {
        SupplierCompany(name: s.vendorName, trade: tradeName(e, s.tradeID), city: s.city, logoID: s.logoID, owner: s.owner, ownerCode: s.ownerCode,
                        reliability: s.reliability, priceLevel: s.discount > 0.0001 ? Currency.percent(s.discount, decimals: 0) + " below list" : "List price")
    }
}

struct YoursMark: View {
    var body: some View {
        MBStatusPill(text: "Yours", state: .live)
    }
}

struct SupplySection<Rows: View>: View {
    var title: String
    @ViewBuilder var rows: () -> Rows

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text(title).mbText(.cardTitle, color: MB.ink).accessibilityAddTraits(.isHeader)
            LazyVStack(alignment: .leading, spacing: 0) { rows() }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
    }
}

struct SupplierOwnerRef: Hashable {
    var code: String
    var name: String
    var company: String
    var trade: String
    var city: String
}

struct SupplierOwnerProfile: View {
    @Environment(GameStore.self) private var store
    var ref: SupplierOwnerRef

    var body: some View {
        if let p = OnlineDirectoryCache.players.first(where: { (q: PlayerProfile) -> Bool in q.code == ref.code }) {
            PlayerProfileView(playerID: p.id)
        } else {
            PlayerProfileView(playerID: "supplier:" + ref.code, preset: Self.profile(ref, week: store.engine?.state.week ?? 0))
        }
    }

    private final class Cache: @unchecked Sendable {
        private let lock = NSLock()
        private var held: [SupplierOwnerRef: PlayerProfile] = [:]

        func profile(_ r: SupplierOwnerRef, _ make: () -> PlayerProfile) -> PlayerProfile {
            lock.lock()
            defer { lock.unlock() }
            if let p = held[r] { return p }
            let p: PlayerProfile = make()
            held[r] = p
            return p
        }
    }

    private static let cache = Cache()
    private static let epoch: Double = 1_767_225_600

    static func profile(_ r: SupplierOwnerRef, week: Int = 0) -> PlayerProfile {
        cache.profile(r) { build(r, week: week) }
    }

    private static func build(_ r: SupplierOwnerRef, week: Int) -> PlayerProfile {
        let id: String = "supplier:" + r.code
        let h: Int = abs(EmblemCatalog.hash("owner" + r.code + r.name))
        let pool: [String] = ["Early player", "Cash positive", "Debt free", "Hired fifty", "Five-star shop", "Season one", "First profit"]
        let badges: [String] = Array(Set([pool[h % pool.count], pool[(h / 7) % pool.count]])).sorted()
        let health: [OnlineCompanyHealth] = [.steady, .growing, .thriving]
        let backdrops: [String] = SeasonRewards.all.filter { (x: SeasonReward) -> Bool in x.kind == .backdrop && x.fitsPlayerCard }.map { (x: SeasonReward) -> String in x.id }.sorted()
        var worn: [String: String] = [:]
        if !backdrops.isEmpty && h % 5 < 4 { worn["backdrop"] = backdrops[(h / 5) % backdrops.count] }
        let look: String = ProfileLookCode.encode(avatar: AvatarLook.generated(for: r.name + r.code), worn: worn, badges: [])
        var companies: [OnlineCompany] = [OnlineCompany(id: id, name: r.company, trade: r.trade, city: r.city, countryCode: "", health: health[h % health.count])]
        let last: String = r.name.split(separator: " ").last.map { (x: Substring) -> String in String(x) } ?? r.name
        let words: [String] = ["Holdings", "Trading", "Services", "Partners", "Group"]
        let trades: [String] = ["Retail", "Wholesale", "Services", "Property", "Transport", "Food"]
        for k in 0..<((h / 11) % 3) {
            companies.append(OnlineCompany(id: id + ":" + String(k), name: last + " " + words[(h / (13 + k)) % words.count], trade: trades[(h / (17 + k)) % trades.count],
                                           city: r.city, countryCode: "", health: health[(h / (19 + k)) % health.count]))
        }
        let privacies: [PrivacyLevel] = [.everyone, .everyone, .everyone, .friends, .friends, .onlyMe]
        let privacy: PrivacyLevel = privacies[(h / 23) % privacies.count]
        let ago: Double = Double(1 + h % 90) * 3_600
        let p = PlayerProfile(id: id, code: r.code, displayName: r.name, avatarColour: AvatarCatalog.colour(for: r.name), countryCode: "",
                              level: 4 + h % 24, badges: badges, privacy: privacy, companyCount: companies.count, companies: companies,
                              gameWeek: 20 + h % 300, tradesCompleted: 30 + (h / 3) % 900, relation: .none,
                              avatarIcon: AvatarCatalog.simulatedIcon(for: r.name), lastSeen: epoch + Double(week) * 604_800 - ago, avatarLook: look)
        return ProfileVisibility.apply(p, relation: .none)
    }
}

struct SupplierCompanyCard: View {
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online: OnlineSession?
    @ObservedObject private var owners: SupplierOwners = SupplierOwners.shared
    var company: SupplierCompany
    var onOpenOwner: (() -> Void)? = nil
    @State private var requesting = false

    private var owner: PlayerProfile? {
        if company.ownerCode.isEmpty { return nil }
        return company.isFill ? SupplierOwnerProfile.profile(company.ownerRef, week: store.engine?.state.week ?? 0) : owners.profiles[company.ownerCode]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            banner
            header
            if company.isOwn {
                YoursMark()
            } else if !company.owner.isEmpty {
                ownerRow
            }
            if company.canRequestOrder {
                Button("Request an order") { requesting = true }
                    .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                    .accessibilityIdentifier("order-request-open")
            }
            VStack(spacing: 0) {
                if !company.size.isEmpty { SupplierFact(label: "Size", value: company.staff > 0 ? "\(company.size), \(company.staff) staff" : company.size) }
                if company.weeksTrading > 0 { SupplierFact(label: "Trading for", value: Self.age(company.weeksTrading)) }
                SupplierFact(label: "Reliability", value: company.reliability.map { (r: Double) -> String in "\(Int(saturating: (r * 100).rounded()))% delivered" } ?? "Not tested yet",
                             tint: (company.reliability ?? 1) < 0.9 ? MB.caution : nil)
                if !company.priceLevel.isEmpty { SupplierFact(label: "Price level", value: company.priceLevel) }
            }
        }
        .accessibilityElement(children: .contain)
        .mbSheet(isPresented: $requesting, detent: .fit) {
            OrderRequestSheet(target: OrderRequestTarget(ownerID: company.ownerID, companyKey: company.companyKey, companyName: company.name, product: company.lineName.isEmpty ? company.trade : company.lineName))
                .environment(store)
        }
        .task(id: company.ownerCode) { if let online, !company.isFill { await owners.load(code: company.ownerCode, online: online) } }
    }

    @ViewBuilder private var banner: some View {
        if LookKit.item(company.backdropID) != nil {
            MBPictureBand(art: .painting(company.backdropID), kind: company.tradeLine, height: 84)
        }
    }

    private var header: some View {
        HStack(alignment: .center, spacing: MB.Space.m) {
            SupplierLogo(logoID: company.logoID, name: company.name)
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text(company.name.tidyText).mbText(.cardTitle, color: MB.ink).lineLimit(2)
                if !company.tradeLine.isEmpty { Text(company.tradeLine.tidyText).mbText(.caption, color: MB.inkSoft).lineLimit(1) }
            }
            Spacer(minLength: 0)
        }
    }

    @ViewBuilder private var ownerRow: some View {
        let open: (() -> Void)? = company.ownerCode.isEmpty ? nil : onOpenOwner
        if let open {
            Button {
                open()
            } label: { ownerLine(chevron: true) }
                .buttonStyle(MBPressStyle())
                .accessibilityLabel("Owner " + company.owner + ", open profile")
        } else {
            ownerLine(chevron: false)
        }
    }

    private func ownerLine(chevron: Bool) -> some View {
        MBRow(title: company.owner.tidyText, subtitle: "Owner", chevron: chevron, leading: {
            MBPortrait(look: AvatarLook.generated(for: company.owner + company.ownerCode), mood: nil, size: .s, label: company.owner)
        })
    }

    static func age(_ weeks: Int) -> String { weeks < 104 ? "\(weeks) weeks" : "\(weeks / 52) years" }
}

struct SupplierLogo: View {
    var logoID: String = ""
    var name: String
    var size: CGFloat = MBCrestWell.Size.s44.rawValue

    var body: some View {
        mark
            .scaleEffect(size / MBCrestWell.Size.s44.rawValue)
            .frame(width: size, height: size)
    }

    @ViewBuilder private var mark: some View {
        if let art = EmpireArt.logo(logoID) {
            MBCrestWell(art: art, size: .s44, label: name)
        } else {
            ZStack {
                Circle().fill(MB.well).overlay(Circle().strokeBorder(MB.hair, lineWidth: MB.Stroke.hair))
                MBIconView(.cart, size: MB.Icon.m, color: MB.brass)
            }
            .frame(width: 36, height: 36)
            .padding(MB.Space.xxs)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(name)
            .accessibilityAddTraits(.isImage)
        }
    }
}

struct SupplierFact: View {
    var label: String
    var value: String
    var tint: Color? = nil

    var body: some View {
        MBRow(title: label, trailing: {
            Text(value.tidyText).mbText(.rowFigure, color: tint ?? MB.ink).multilineTextAlignment(.trailing).lineLimit(2)
        })
    }
}
