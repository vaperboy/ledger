import SwiftUI
import GameCore
import Businesses
import Countries
import Simulation

@MainActor enum OwnedArchitectStyles {
    static func ids(country: String, owns: ((String) -> Bool)? = nil) -> Set<String> {
        let has: (String) -> Bool = owns ?? { SeasonModel.shared.owns($0) }
        return Set(PremisesLooks.items.filter { $0.isSpecial && $0.slot == .roof && $0.fits(country: country) && has($0.id) }.map(\.id))
    }
}

struct CompanyLookTile: Identifiable, Equatable {
    var id: String
    var title: String
    var icon: MBIcon
    var route: CompanyLookRoute?
    var note: String = ""

    static func all(parts: [BuildingLookPart], notes: [BuildingLookPart: String] = [:]) -> [CompanyLookTile] {
        func building(_ part: BuildingLookPart, _ id: String, _ title: String, _ icon: MBIcon) -> [CompanyLookTile] {
            guard parts.contains(part) else { return [] }
            return [CompanyLookTile(id: "company-look-" + id, title: title, icon: icon, route: .building(part), note: notes[part] ?? "")]
        }
        let editor: [CompanyLookTile] = [
            CompanyLookTile(id: "company-look-logo", title: "Logo", icon: .diamond, route: .edit(.logo)),
            CompanyLookTile(id: "company-look-banner", title: "Banner", icon: .flag, route: .edit(.banner)),
            CompanyLookTile(id: "company-look-name", title: "Name", icon: .edit, route: .edit(.name)),
        ]
        let shell: [CompanyLookTile] = building(.walls, "walls", "Walls", .home) + building(.outside, "roof", "Roof", .projects)
            + building(.season, "season", "Season", .sun) + building(.styles, "styles", "Styles", .crown)
        return editor + shell + [CompanyLookTile(id: "company-where", title: "Where seen", icon: .globe, route: nil)]
    }

    @MainActor static func of(_ e: GameEngine, companyID: Int, owns: ((String) -> Bool)? = nil) -> [CompanyLookTile] {
        guard let read = e.premisesLookRead(companyID: companyID) else {
            guard LaterFeatures.offers(.buildingCustomising) else { return all(parts: []) }
            let note: String = BuildingLookText.tileNote(e, companyID: companyID)
            return all(parts: BuildingLookPart.allCases, notes: Dictionary(uniqueKeysWithValues: BuildingLookPart.allCases.map { (p: BuildingLookPart) -> (BuildingLookPart, String) in (p, note) }))
        }
        let shown: Bool = e.showsBuildingLooks(companyID: companyID)
        guard shown || !OwnedArchitectStyles.ids(country: read.country, owns: owns).isEmpty else { return all(parts: []) }
        var parts: [BuildingLookPart] = BuildingLookPart.allCases
        if let composer = BuildingComposer.bundled,
           let base = PremisesArt.base(e, companyID: companyID, building: read.building, country: read.country),
           PremisesArt.oneDesign(base, composer: composer) {
            parts = [.outside, .season]
        }
        if !shown { parts = parts.filter { $0 == .styles } }
        func chosen(_ slot: PremisesLookSlot) -> String {
            read.look.chosen[slot.rawValue].flatMap { (id: String) -> String? in PremisesLooks.item(id)?.name } ?? BuildingLookText.asBuilt
        }
        let season: String = read.look.followSeason ? "Follows the season" : BuildingLookText.sceneTitle(read.look.scene)
        return all(parts: parts, notes: [.walls: chosen(.wall), .outside: chosen(.roof), .season: season])
    }
}

struct BusinessLook: Equatable {
    var logo = ""
    var banner = ""
    var sign: SignStyle = .board
    var lettering: SignLettering = .clean

    @MainActor static func of(_ e: GameEngine, _ co: Company) -> BusinessLook {
        let sign: (style: SignStyle, lettering: SignLettering) = e.companySign(companyID: co.id)
        return BusinessLook(logo: e.companyLogoID(companyID: co.id), banner: LookKit.companyGround(e, co.id)?.id ?? "",
                            sign: sign.style, lettering: sign.lettering)
    }

    func picking(_ itemID: String) -> BusinessLook {
        var next: BusinessLook = self
        let value: String = String(itemID.drop { (c: Character) -> Bool in c != "." }.dropFirst())
        if itemID.hasPrefix("logo.") { next.logo = value }
        else if itemID.hasPrefix("banner.") { next.banner = value }
        return next
    }

    func save(over now: BusinessLook, companyID: Int, perks: Set<String>, to g: inout GameEngine) {
        if logo != now.logo { _ = g.setCompanyLogo(companyID: companyID, logoID: logo, perks: perks) }
        if banner != now.banner { _ = g.setCompanyBackdrop(companyID: companyID, id: banner) }
        if sign != now.sign || lettering != now.lettering { _ = g.setCompanySign(companyID: companyID, style: sign, lettering: lettering) }
    }
}

enum BusinessTab: String, CaseIterable, Hashable {
    case logo = "Logo", banner = "Banner", name = "Name"

    var title: String { rawValue }
    var identifier: String { "company-look-" + rawValue.lowercased() }
}

struct CompanyLogoItem: Identifiable, Equatable {
    var id: String
    var name: String
    var unlocked: Bool
    var worn: Bool
    var source: LogoCatalogue.Source
    var usedOn: String?

    var label: String {
        if worn { return "In use" }
        if let usedOn { return "On " + usedOn }
        if unlocked { return "" }
        switch source {
        case .free: return ""
        case .level(let n): return "At level \(n)"
        case .box: return "In boxes"
        case .plan(let perk): return perk == "founder" ? "Founder plan" : perk.capitalized + " plan"
        }
    }

    var tryingDetail: String {
        if unlocked { return "It is yours. Not saved yet." }
        switch source {
        case .free: return "Not yours yet."
        case .level(let n): return "Not yours yet. It opens at level \(n)."
        case .box: return "Not yours yet. You win it in a box."
        case .plan: return "Not yours yet. It comes with the Founder plan."
        }
    }

    @MainActor static func all(_ e: GameEngine, _ co: Company, worn: String, perks: Set<String>) -> [CompanyLogoItem] {
        let items: [CompanyLogoItem] = e.logoChoices(perks: perks).map { (c: LogoChoice) -> CompanyLogoItem in
            CompanyLogoItem(id: c.id, name: c.logo.name, unlocked: c.unlocked, worn: c.id == worn, source: c.logo.source,
                            usedOn: e.companyUsingLogo(c.id, besides: co.id)?.name)
        }
        return items.filter(\.worn) + items.filter { !$0.worn && $0.unlocked } + items.filter { !$0.worn && !$0.unlocked }
    }
}

struct CompanyBannerItem: Identifiable, Equatable {
    var id: String
    var title: String
    var owned: Bool
    var worn: Bool
    var price: Int?
    var collection: Bool
    var usedOn: String?

    var label: String {
        if worn { return "In use" }
        if let usedOn { return "On " + usedOn }
        if owned { return "" }
        if let price { return StoreText.gold(price) }
        return collection ? "Finish the set" : "In boxes"
    }

    @MainActor static func all(_ e: GameEngine, _ co: Company, worn: String) -> [CompanyBannerItem] {
        let owned: [SeasonReward] = BannerChoices.owned(ownedIDs: LookKit.ownedLooks(level: e.playerLevel.level))
        let ownedIDs: Set<String> = Set(owned.map(\.id))
        let others: [Company] = e.state.companies.filter { (c: Company) -> Bool in c.status.isLive && c.id != co.id }
        func holder(_ id: String) -> String? { others.first { (c: Company) -> Bool in e.companyBackdrop(companyID: c.id) == id }?.name }
        let prices = StorePrices()
        let plain = CompanyBannerItem(id: "", title: "No banner", owned: true, worn: worn.isEmpty, price: nil, collection: false, usedOn: nil)
        let mine: [CompanyBannerItem] = owned.map { (r: SeasonReward) -> CompanyBannerItem in
            CompanyBannerItem(id: r.id, title: r.title, owned: true, worn: r.id == worn, price: nil, collection: false, usedOn: holder(r.id))
        }
        let rest: [CompanyBannerItem] = GoldCosmetics.all.filter { (c: GoldCosmetic) -> Bool in
            c.item.kind == .backdrop && c.item.fitsCompany && !ownedIDs.contains(c.id)
        }.map { (c: GoldCosmetic) -> CompanyBannerItem in
            CompanyBannerItem(id: c.id, title: c.item.title, owned: false, worn: false, price: prices.price(c.id),
                              collection: c.source == .collection, usedOn: nil)
        }
        let first: [CompanyBannerItem] = mine.filter(\.worn) + (plain.worn ? [plain] : [])
        return first + mine.filter { !$0.worn } + (plain.worn ? [] : [plain]) + rest
    }
}

extension CompanyLogoItem {
    var tileLine: String { label.isEmpty && unlocked ? "Yours" : label }
}

enum CompanyLookWords {
    static let seen = "This is how others see you."
    static let sign = "People find you by this sign."
    static let renamedLately = "You changed the name lately."
    static let colours = "The page takes its colours from the banner."

    static func waysToWin(_ sources: [LogoCatalogue.Source]) -> String {
        var ways: [String] = []
        if sources.contains(where: { if case .box = $0 { return true } else { return false } }) { ways.append("in boxes") }
        if sources.contains(where: { if case .level = $0 { return true } else { return false } }) { ways.append("with levels") }
        if sources.contains(where: { if case .plan(let perk) = $0 { return perk == "founder" } else { return false } }) { ways.append("with the Founder plan") }
        if sources.contains(where: { if case .plan(let perk) = $0 { return perk != "founder" } else { return false } }) { ways.append("with a plan") }
        guard let last = ways.popLast() else { return "" }
        let joined: String = ways.isEmpty ? last : ways.joined(separator: ", ") + " and " + last
        return joined.prefix(1).uppercased() + joined.dropFirst()
    }

    static func wait(weeks: Int) -> String {
        "You can change it again in \(weeks) game \(weeks == 1 ? "week" : "weeks")."
    }

    static func head(now: BusinessLook, shown: BusinessLook, tab: BusinessTab, logo: CompanyLogoItem?, banner: CompanyBannerItem?,
                     renameWait: Int) -> (title: String, detail: String) {
        if tab == .logo, shown.logo != now.logo, let logo { return ("You are trying the \(logo.name).", logo.tryingDetail) }
        if tab == .banner, shown.banner != now.banner, let banner {
            return ("You are trying \(banner.title).", banner.owned ? "It is yours. Not saved yet." : "Not yours yet.")
        }
        if tab == .name, shown.sign != now.sign { return ("You are trying \(shown.sign.rawValue).", "It is free. Not saved yet.") }
        if tab == .name, shown.lettering != now.lettering { return ("You are trying \(shown.lettering.rawValue.capitalized) letters.", "It is free. Not saved yet.") }
        if tab == .name, renameWait > 0 { return (renamedLately, wait(weeks: renameWait)) }
        return (tab == .name ? sign : seen, "")
    }
}

enum CompanyShowPlace: String, CaseIterable, Identifiable {
    case map, profile, rankings, marketplace, group

    var id: String { rawValue }

    var title: String {
        switch self {
        case .map: return "On the map"
        case .profile: return "Your profile"
        case .rankings: return "Rankings"
        case .marketplace: return "Marketplace"
        case .group: return "In your Group"
        }
    }

    static func mapPlaceID(_ e: GameEngine, companyID: Int) -> String? {
        e.state.premises(ofBusiness: companyID).building.map { (ref: AssetRef) -> String in PropertyThing.placeID(ref) }
    }

    func detail(_ standing: CompanyTradeStanding?) -> String {
        switch self {
        case .map: return "Your places in the city"
        case .profile: return "With your other companies"
        case .rankings: return standing?.line ?? "Against other players"
        case .marketplace: return "When you buy or sell"
        case .group: return "Block in your colour"
        }
    }

    var link: String {
        switch self {
        case .map: return "Map"
        case .profile: return "Profile"
        case .rankings: return "Rankings"
        case .marketplace: return "Market"
        case .group: return "Group"
        }
    }

    @MainActor func open(in store: GameStore, companyID: Int) {
        switch self {
        case .map:
            if let e = store.engine, let place = Self.mapPlaceID(e, companyID: companyID) {
                store.showOnMap(offerID: place)
            } else {
                store.selectTab(.build, resetRoot: true)
            }
        case .profile: store.openApp(.profile, above: true)
        case .rankings: store.openApp(.rankings, tab: .board, above: true)
        case .marketplace: store.openApp(.marketplace, above: true)
        case .group: store.selectTab(.group, resetRoot: true)
        }
    }
}

enum BannerChoices {
    static func owned(ownedIDs: Set<String>) -> [SeasonReward] {
        var seen = Set<String>()
        let all: [SeasonReward] = (SeasonRewards.all + GoldCosmetics.all.map { (g: GoldCosmetic) -> SeasonReward in g.item })
            .filter { (r: SeasonReward) -> Bool in LookKit.fitsCompanyGround(r) && ownedIDs.contains(r.id) && seen.insert(r.id).inserted }
        return all.sorted { (a: SeasonReward, b: SeasonReward) -> Bool in a.kind == b.kind ? a.title < b.title : a.kind == .backdrop }
    }
}

struct CompanyCardShare: Transferable {
    var face: CompanyFace

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .png) { (item: CompanyCardShare) -> Data in
            await CompanyCardFace.png(item.face)
        }
    }
}
