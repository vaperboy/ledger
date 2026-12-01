import SwiftUI
import Countries
import Businesses
import Simulation

// Yellow when a supplier may not cover what the company needs, red when it cannot; nothing when it can.
struct FitMark: View {
    var fit: SupplyFit

    var body: some View {
        if let text = fit.mark {
            AcctPill(text: text, tone: fit == .cannot ? .bad : .warn)
                .accessibilityLabel(text)
        }
    }
}

// The facts every supplier company shows, whoever runs it.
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
    // The banner the owner chose for the company; empty shows no banner.
    var backdropID: String = ""
    // Set for your own companies, so each shows once however many ways it can charge.
    var companyID: Int? = nil
    // A fill-in seller: its owner card is built on the device from the seed.
    var isFill: Bool = false

    var ownerRef: SupplierOwnerRef { SupplierOwnerRef(code: ownerCode, name: owner, company: name, trade: trade, city: city) }

    var tradeLine: String { [trade, city].filter { (s: String) -> Bool in !s.isEmpty }.joined(separator: " \u{00B7} ") }

    static func tradeName(_ e: GameEngine?, _ id: String) -> String { e?.data.catalog[id]?.name ?? "" }

    // A fill-in seller gets a stable banner from its name, like most players have one; none for a few, as with real players.
    static func fillBackdrop(_ name: String) -> String {
        let h: Int = abs(EmblemCatalog.hash("banner" + name))
        let ids: [String] = SeasonRewards.all.filter { (r: SeasonReward) -> Bool in r.kind == .backdrop && r.fitsCompany }.map { (r: SeasonReward) -> String in r.id }.sorted()
        return h % 5 < 3 && !ids.isEmpty ? ids[(h / 5) % ids.count] : ""
    }

    static func from(_ o: SupplyOfferRow, engine e: GameEngine?) -> SupplierCompany {
        SupplierCompany(name: o.name, trade: tradeName(e, o.tradeID), city: o.city, logoID: o.logoID, owner: o.isOwn ? "" : o.owner, ownerCode: o.ownerCode,
                        size: o.size, staff: o.staff, weeksTrading: o.weeksTrading, reliability: o.trust, priceLevel: o.priceLevel, isOwn: o.isOwn,
                        backdropID: o.fillSlot != nil ? fillBackdrop(o.name) : o.backdropID, companyID: o.companyID, isFill: o.fillSlot != nil)
    }

    // The logo and banner come from the selling company: your own company's current look, or what the listing carries. Never the viewer's.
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
                               isOwn: l.companyID != nil, backdropID: backdrop, companyID: l.companyID)
    }

    static func from(_ s: ItemModels.SupplyLine, engine e: GameEngine?) -> SupplierCompany {
        SupplierCompany(name: s.vendorName, trade: tradeName(e, s.tradeID), city: s.city, logoID: s.logoID, owner: s.owner, ownerCode: s.ownerCode,
                        reliability: s.reliability, priceLevel: s.discount > 0.0001 ? Currency.percent(s.discount, decimals: 0) + " below list" : "List price")
    }
}

// A quiet mark for the player's own companies.
struct YoursMark: View {
    @Environment(\.outsidePalette) private var P

    var body: some View {
        Text("Yours")
            .textStyle(.caption, tint: P.accent, weight: .medium)
            .padding(.horizontal, Theme.Space.xs).padding(.vertical, 1)
            .overlay(Capsule().stroke(P.accent.opacity(0.35), lineWidth: 1))
            .accessibilityLabel("Your own company")
    }
}

// One supplier section (Stock, Upkeep, Transport, Services): a clear header and the rows under it.
// The company screen and the group screen both use it, so both read the same.
struct SupplySection<Rows: View>: View {
    @Environment(\.outsidePalette) private var P
    var title: String
    @ViewBuilder var rows: () -> Rows

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.xs) {
            Text(title).textStyle(.headline, tint: P.ink).accessibilityAddTraits(.isHeader)
            VStack(alignment: .leading, spacing: 0) { rows() }
                .padding(.horizontal, Theme.Space.m)
                .background(RoundedRectangle(cornerRadius: Theme.Radius.medium, style: .continuous).fill(P.card))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// Who owns a supplier company, enough to open their player card.
struct SupplierOwnerRef: Hashable {
    var code: String
    var name: String
    var company: String
    var trade: String
    var city: String
}

// The owner's player card. A known player opens their profile; otherwise the card is built from the supplier company.
struct SupplierOwnerProfile: View {
    var ref: SupplierOwnerRef

    var body: some View {
        if let p = OnlineDirectoryCache.players.first(where: { (q: PlayerProfile) -> Bool in q.code == ref.code }) {
            PlayerProfileView(playerID: p.id)
        } else {
            PlayerProfileView(playerID: "supplier:" + ref.code, preset: Self.profile(ref))
        }
    }

    // A fill-in seller's owner, drawn from the seed alone so the card never changes: look, backdrop, level, weeks played and companies.
    static func profile(_ r: SupplierOwnerRef) -> PlayerProfile {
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
        // The same three settings real players have; companies are hidden from non-friends by the usual visibility rules.
        let privacies: [PrivacyLevel] = [.everyone, .everyone, .everyone, .friends, .friends, .onlyMe]
        let privacy: PrivacyLevel = privacies[(h / 23) % privacies.count]
        let ago: Double = Double(1 + h % 90) * 3_600
        let p = PlayerProfile(id: id, code: r.code, displayName: r.name, avatarColour: AvatarCatalog.colour(for: r.name), countryCode: "",
                              level: 4 + h % 24, badges: badges, privacy: privacy, companyCount: companies.count, companies: companies,
                              gameWeek: 20 + h % 300, tradesCompleted: 30 + (h / 3) % 900, relation: .none,
                              avatarIcon: AvatarCatalog.simulatedIcon(for: r.name), lastSeen: Date().timeIntervalSince1970 - ago, avatarLook: look)
        return ProfileVisibility.apply(p, relation: FillInFriends.relation(id))
    }
}

// Friend requests to fill-in owners: kept on the device, shown as sent and never answered, so they never fail.
enum FillInFriends {
    private static let key = "fillInFriendRelations"

    static func relation(_ id: String) -> FriendRelation {
        let d: [String: String] = UserDefaults.standard.dictionary(forKey: key) as? [String: String] ?? [:]
        return d[id].flatMap { (v: String) -> FriendRelation? in FriendRelation(rawValue: v) } ?? .none
    }

    static func set(_ id: String, _ r: FriendRelation) {
        var d: [String: String] = UserDefaults.standard.dictionary(forKey: key) as? [String: String] ?? [:]
        d[id] = r.rawValue
        UserDefaults.standard.set(d, forKey: key)
    }
}

// A supplier's company card: who runs it, how big it is, how reliably it delivers and what it charges.
struct SupplierCompanyCard: View {
    @Environment(\.outsidePalette) private var P
    @Environment(OnlineSession.self) private var online: OnlineSession?
    @ObservedObject private var owners: SupplierOwners = SupplierOwners.shared
    var company: SupplierCompany
    var onOpenOwner: (() -> Void)? = nil

    private var owner: PlayerProfile? {
        if company.ownerCode.isEmpty { return nil }
        return company.isFill ? SupplierOwnerProfile.profile(company.ownerRef) : owners.profiles[company.ownerCode]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            // The company's own banner sits behind its header; a scrim keeps the white text readable.
            header
                .background {
                    if let r = LookKit.item(company.backdropID) {
                        BackdropFill(reward: r, scrim: 0.5)
                            .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.medium, style: .continuous))
                            .accessibilityHidden(true)
                    }
                }
            if company.isOwn {
                YoursMark()
            } else if !company.owner.isEmpty {
                SupplierOwnerLine(name: company.owner, onOpen: company.ownerCode.isEmpty ? nil : onOpenOwner)
                if let p = owner, p.relation == .none || p.relation == .requestSent { SupplierFriendButton(player: p) }
            }
            VStack(spacing: Theme.Space.xxs) {
                if !company.size.isEmpty { SupplierFact(label: "Size", value: company.staff > 0 ? "\(company.size), \(company.staff) staff" : company.size) }
                if company.weeksTrading > 0 { SupplierFact(label: "Trading for", value: Self.age(company.weeksTrading)) }
                SupplierFact(label: "Reliability", value: company.reliability.map { (r: Double) -> String in "\(Int(saturating: (r * 100).rounded()))% delivered" } ?? "Not tested yet",
                             tint: (company.reliability ?? 1) < 0.9 ? P.caution : nil)
                if !company.priceLevel.isEmpty { SupplierFact(label: "Price level", value: company.priceLevel) }
            }
        }
        .accessibilityElement(children: .contain)
        .task(id: company.ownerCode) { if let online, !company.isFill { await owners.load(code: company.ownerCode, online: online) } }
    }

    private var header: some View {
        let banner: Bool = LookKit.item(company.backdropID) != nil
        return HStack(alignment: .center, spacing: Theme.Space.m) {
            SupplierLogo(logoID: company.logoID, name: company.name, size: 48)
            VStack(alignment: .leading, spacing: Theme.Space.xxs) {
                Text(company.name.tidyText).textStyle(.headline, tint: banner ? Color.white : nil).lineLimit(2).multilineTextAlignment(.leading)
                if !company.tradeLine.isEmpty { Text(company.tradeLine.tidyText).textStyle(.caption, tint: banner ? Color.white.opacity(0.85) : P.inkSoft).lineLimit(1) }
            }
            Spacer(minLength: 0)
        }
        .padding(banner ? Theme.Space.m : 0)
        .frame(minHeight: banner ? 96 : 0)
    }

    static func age(_ weeks: Int) -> String { weeks < 104 ? "\(weeks) weeks" : "\(weeks / 52) years" }
}

// A supplier company's own logo over its own banner; a neutral tile when it has no banner.
struct SupplierTile: View {
    @Environment(\.outsidePalette) private var P
    var company: SupplierCompany
    var size: CGFloat = 44

    var body: some View {
        ZStack {
            if let r = LookKit.item(company.backdropID) {
                BackdropStill(reward: r, scrim: 0.25)
            } else {
                P.inset
            }
            SupplierLogo(logoID: company.logoID, name: company.name, size: size * 0.7)
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.26, style: .continuous))
        .accessibilityHidden(true)
    }
}

struct SupplierLogo: View {
    var logoID: String = ""
    var name: String
    var size: CGFloat = 64

    var body: some View {
        if !logoID.isEmpty && LogoCatalogue.logo(logoID) != nil {
            LogoBadge(logoID: logoID, size: size, glyph: Glyph.suppliers)
        } else {
            ThumbnailView(kind: .logo, key: name, size: size, shape: .square, glyph: Glyph.suppliers, initials: name)
        }
    }
}

struct SupplierOwnerLine: View {
    @Environment(\.outsidePalette) private var P
    var name: String
    var onOpen: (() -> Void)? = nil

    var body: some View {
        if let onOpen {
            Button {
                MBHaptics.play(.tick)
                onOpen()
            } label: { line(chevron: true) }
                .buttonStyle(PressableStyle())
                .accessibilityLabel("Owner " + name + ", open profile")
        } else {
            line(chevron: false)
        }
    }

    private func line(chevron: Bool) -> some View {
        HStack(spacing: Theme.Space.s) {
            PlayerAvatar(name: name, isYou: false, size: 28)
            VStack(alignment: .leading, spacing: 0) {
                Text("Owner").textStyle(.caption, tint: P.inkFaint)
                Text(name.tidyText).textStyle(.body, tint: chevron ? P.accent : nil).lineLimit(1)
            }
            if chevron { LedgerGlyph(glyph: Glyph.chevron, size: Theme.Icon.small, tint: P.inkFaint) }
        }
        .frame(minHeight: 44, alignment: .leading)
        .contentShape(Rectangle())
    }
}

struct SupplierFact: View {
    @Environment(\.outsidePalette) private var P
    var label: String
    var value: String
    var tint: Color? = nil

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Theme.Space.s) {
            Text(label).textStyle(.caption, tint: P.inkFaint)
            Spacer(minLength: Theme.Space.s)
            Text(value.tidyText).textStyle(.body, tint: tint, numeric: true).multilineTextAlignment(.trailing).lineLimit(2)
        }
        .accessibilityElement(children: .combine)
    }
}

// Sends a friend request to the player who runs a supplier, through the same request the friends screen and profiles use.
struct SupplierFriendButton: View {
    @Environment(OnlineSession.self) private var online: OnlineSession?
    @Environment(\.outsidePalette) private var P
    var player: PlayerProfile
    @State private var busy = false
    @State private var message = ""
    @State private var sentHere = false

    private var fillIn: Bool { player.id.hasPrefix("supplier:") }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.xxs) {
            if player.relation == .requestSent || sentHere {
                Text("Friend request sent").textStyle(.caption, tint: P.inkSoft)
            } else {
                Button(busy ? "Sending" : "Add friend") { Task { await send() } }
                    .buttonStyle(SecondaryButtonStyle(size: .compact))
                    .disabled(busy)
                    .accessibilityIdentifier("supplier-add-friend")
            }
            if !message.isEmpty { Text(message).textStyle(.caption, tint: P.caution) }
        }
    }

    private func send() async {
        if fillIn {
            FillInFriends.set(player.id, .requestSent)
            MBHaptics.play(.outcomeGood)
            sentHere = true
            return
        }
        guard let online else { return }
        busy = true
        defer { busy = false }
        do {
            try await online.service.sendFriendRequest(to: player.id)
            MBHaptics.play(.outcomeGood)
        } catch OnlineError.requestPending {
            // already asked; show it as sent
        } catch {
            message = (error as? LocalizedError)?.errorDescription ?? "Could not send the request. Try again."
            return
        }
        var sent: PlayerProfile = player
        sent.relation = .requestSent
        SupplierOwners.shared.update(sent)
    }
}
