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
    var isNone: Bool = false
    var ownerID: String = ""
    var companyKey: String = ""
    var lineName: String = ""
    var persona: Persona? = nil

    var canRequestRegularOrders: Bool { !isOwn && !isNone && !ownerID.isEmpty && !companyKey.isEmpty && UUID(uuidString: ownerID) != nil }

    var ownerRef: SupplierOwnerRef { SupplierOwnerRef(code: ownerCode, name: owner, company: name, trade: trade, city: city) }

    var tradeLine: String { [trade, city].filter { (s: String) -> Bool in !s.isEmpty }.joined(separator: " \u{00B7} ") }

    static func tradeName(_ e: GameEngine?, _ id: String) -> String { e?.data.catalog[id]?.name ?? "" }

    static func from(_ o: SupplyOfferRow, engine e: GameEngine?) -> SupplierCompany {
        SupplierCompany(name: o.name, trade: tradeName(e, o.tradeID), city: o.city, logoID: o.logoID, owner: o.isOwn ? "" : o.owner, ownerCode: o.ownerCode,
                        staff: o.staff, reliability: o.trust, priceLevel: o.priceLevel, isOwn: o.isOwn,
                        backdropID: o.backdropID, companyID: o.companyID, isNone: o.isNone, persona: o.persona)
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
                               reliability: l.record.ordersTotal == 0 ? nil : l.record.deliveredShare, priceLevel: SupplyMarketWords.priceLevel(l.priceFactor),
                               isOwn: l.companyID != nil, backdropID: backdrop, companyID: l.companyID, ownerID: l.ownerID, companyKey: l.companyKey, lineName: l.lineName)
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
    var ref: SupplierOwnerRef

    var body: some View {
        if let p = OnlineDirectoryCache.players.first(where: { (q: PlayerProfile) -> Bool in q.code == ref.code }) {
            PlayerProfileView(playerID: p.id)
        } else {
            MBEmptyState.nothingFound(title: "This owner is not listed.")
        }
    }
}

struct SupplierCompanyCard: View {
    @Environment(OnlineSession.self) private var online: OnlineSession?
    @ObservedObject private var owners: SupplierOwners = SupplierOwners.shared
    var company: SupplierCompany
    var onOpenOwner: (() -> Void)? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            banner
            header
            if company.isOwn {
                YoursMark()
            } else if company.isNone {
                Text("Bought at the open market price.").mbText(.caption, color: MB.inkSoft)
                if let p = company.persona { PersonaCard(persona: p, role: "Wholesale") }
            } else if !company.owner.isEmpty {
                ownerRow
            }
            if company.canRequestRegularOrders {
                RegularOrderRequest(target: DeskRequestTarget(sellerID: company.ownerID, companyKey: company.companyKey, companyName: company.name,
                                                              product: company.lineName.isEmpty ? company.trade : company.lineName))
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
        .task(id: company.ownerCode) { if let online { await owners.load(code: company.ownerCode, online: online) } }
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
                Text(company.name).mbText(.cardTitle, color: MB.ink).lineLimit(2)
                if !company.tradeLine.isEmpty { Text(company.tradeLine).mbText(.caption, color: MB.inkSoft) }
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
        MBRow(title: company.owner, subtitle: "Owner", chevron: chevron, leading: {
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
        if let art = TradeArt.logo(logoID) {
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
            Text(value).mbText(.rowFigure, color: tint ?? MB.ink).multilineTextAlignment(.trailing).lineLimit(2)
        })
    }
}
