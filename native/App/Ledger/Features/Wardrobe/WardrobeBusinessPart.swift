import SwiftUI
import GameCore
import Businesses
import Countries
import Simulation

struct BusinessLook: Equatable {
    var hue = ""
    var mark = ""
    var logo = ""
    var banner = ""
    var sign: SignStyle = .board
    var lettering: SignLettering = .clean

    @MainActor static func of(_ e: GameEngine, _ co: Company) -> BusinessLook {
        let style: (theme: String, badge: String) = e.companyStyle(companyID: co.id)
        let sign: (style: SignStyle, lettering: SignLettering) = e.companySign(companyID: co.id)
        return BusinessLook(hue: style.theme, mark: style.badge, logo: e.companyLogoID(companyID: co.id), banner: LookKit.companyGround(e, co.id)?.id ?? "",
                            sign: sign.style, lettering: sign.lettering)
    }

    func save(over now: BusinessLook, companyID: Int, perks: Set<String>, to g: inout GameEngine) {
        if logo != now.logo {
            if logo.isEmpty { g.clearCompanyLogo(companyID: companyID) } else { _ = g.setCompanyLogo(companyID: companyID, logoID: logo, perks: perks) }
        }
        if hue != now.hue || mark != now.mark { _ = g.setCompanyStyle(companyID: companyID, theme: hue, badge: mark) }
        if banner != now.banner { _ = g.setCompanyBackdrop(companyID: companyID, id: banner) }
        if sign != now.sign || lettering != now.lettering { _ = g.setCompanySign(companyID: companyID, style: sign, lettering: lettering) }
    }
}

enum BusinessTab: String, CaseIterable, Hashable {
    case colour = "Colour", icon = "Icon", banner = "Banner", name = "Name"

    var title: String { self == .icon ? "Logo" : rawValue }

    var pageTitle: String { self == .name ? "Name and sign" : title }

    var glyph: MBIcon {
        switch self {
        case .colour: return .sun
        case .icon: return .star
        case .banner: return .eye
        case .name: return .tag
        }
    }

    var identifier: String { "company-look-" + rawValue.lowercased() }
}

enum CompanyLookRoute: Hashable {
    case part(BusinessTab)
    case building(BuildingLookPart)
}

struct WardrobeBusinessPart: View {
    @Binding var companyID: Int?
    @Environment(GameStore.self) var store

    private var activeID: Int {
        companyID ?? store.engine?.state.companies.first(where: { (c: Company) -> Bool in c.status.isLive })?.id ?? -1
    }

    var body: some View {
        if let e = store.engine, let co = e.state.company(activeID) {
            CompanyLookHub(companyID: co.id) { chips(e, co) }
                .id(co.id)
        } else {
            MBScroll { MBEmptyState.nothingYet(title: "Start a business and its look is chosen here.") }
        }
    }

    @ViewBuilder private func chips(_ e: GameEngine, _ co: Company) -> some View {
        let live: [Company] = e.state.companies.filter { (c: Company) -> Bool in c.status.isLive }
        if live.count > 1 {
            ScrollView(.horizontal) {
                HStack(spacing: MB.Space.s) {
                    ForEach(live) { (c: Company) in
                        Button { MBHaptics.play(.select); companyID = c.id } label: {
                            Text(c.name).mbText(.caption, color: c.id == co.id ? MB.brassInk : MB.ink).lineLimit(1)
                                .padding(.horizontal, MB.Space.m)
                                .frame(minHeight: MB.Space.touch)
                                .background(Capsule().fill(MBInk(c.id == co.id ? MB.brass : MB.well)))
                        }
                        .buttonStyle(MBPressStyle())
                        .accessibilityAddTraits(c.id == co.id ? .isSelected : [])
                        .accessibilityIdentifier("wardrobe-business-\(c.id)")
                    }
                }
            }
            .scrollIndicators(.hidden)
        }
    }
}

struct CompanyLookPage: View {
    var companyID: Int
    @Environment(GameStore.self) var store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        if let e = store.engine, let co = e.state.company(companyID) {
            CompanyLookHub(companyID: companyID) { EmptyView() }
                .mbScreen(title: "Company look", subtitle: co.name, trailing: { MBGoldPill(id: "wardrobe") })
                .modifier(CompanyColours(companyID: companyID))
        } else {
            MBEmptyState(drawing: .emptyCompanyGone, title: "This company no longer exists.", actionTitle: "Back", action: { dismiss() })
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .mbScreen(title: "Company look")
        }
    }
}

struct CompanyLookHub<Top: View>: View {
    var companyID: Int
    @ViewBuilder var top: Top

    @Environment(GameStore.self) var store
    @Environment(\.dynamicTypeSize) private var type
    @ObservedObject private var season = SeasonModel.shared
    @State private var route: CompanyLookRoute?
    @AppStorage("ledger.businessLookExplained") private var explained = false

    var body: some View {
        MBScroll(lazy: false) {
            VStack(alignment: .leading, spacing: MB.Space.m) {
                top
                if let e = store.engine, let co = e.state.company(companyID) {
                    content(e, co)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .navigationDestination(item: $route) { (r: CompanyLookRoute) in destination(r) }
    }

    @ViewBuilder private func content(_ e: GameEngine, _ co: Company) -> some View {
        let look: BusinessLook = BusinessLook.of(e, co)
        CompanyHeroPicture(company: co, look: look)
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            Text("Make it yours").mbText(.pageTitle, color: MB.ink).accessibilityAddTraits(.isHeader)
            Text("Everything you change here is seen by every player.").mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
        }
        let placeNote: String = BuildingLookText.tileNote(e, companyID: co.id)
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: MB.Space.s), count: type.isAccessibilitySize ? 2 : 3), spacing: MB.Space.s) {
            ForEach(BusinessTab.allCases, id: \.self) { (t: BusinessTab) in
                tile(t.title, t.glyph, t.identifier) { route = .part(t) }
            }
            buildingTiles(placeNote)
            tile("Where seen", .pin, "company-where") { store.push(.companyShows(companyID), here: true) }
        }
        if !explained { BusinessLookIntro { MBHaptics.play(.tick); withAnimation(MBMotion.enter) { explained = true } } }
    }

    @ViewBuilder private func buildingTiles(_ note: String) -> some View {
        tile("Walls", .home, "company-look-walls", note: note) { route = .building(.walls) }
        tile("Roof", .chartUp, "company-look-roof", note: note) { route = .building(.outside) }
        tile("Season", .snow, "company-look-season", note: note) { route = .building(.season) }
        tile("Styles", .gift, "company-look-styles", note: note) { route = .building(.styles) }
    }

    private func tile(_ title: String, _ glyph: MBIcon, _ identifier: String, note: String = "", _ open: @escaping () -> Void) -> some View {
        Button {
            MBHaptics.play(.tick)
            open()
        } label: {
            tileFace(title, glyph, note)
        }
        .buttonStyle(MBPressStyle())
        .accessibilityLabel(note.isEmpty ? title : title + ", " + note)
        .accessibilityIdentifier(identifier)
    }

    private func tileFace(_ title: String, _ glyph: MBIcon, _ note: String) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            MBIconView(glyph, size: MB.Icon.l, color: MB.brass)
            Spacer(minLength: 0)
            Text(title).mbText(.name, color: MB.ink).lineLimit(2).minimumScaleFactor(0.8).multilineTextAlignment(.leading)
            if !note.isEmpty {
                Text(note).mbText(.micro, color: MB.inkSoft).lineLimit(2).minimumScaleFactor(0.8).multilineTextAlignment(.leading)
            }
        }
        .padding(MB.Space.m)
        .frame(maxWidth: .infinity, minHeight: 84, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: MB.Radius.stage, style: .continuous).fill(MBInk(MB.well)))
        .contentShape(Rectangle())
    }

    @ViewBuilder private func destination(_ r: CompanyLookRoute) -> some View {
        switch r {
        case .part(let t): CompanyLookStudio(companyID: companyID, tab: t)
        case .building(let p): CompanyBuildingLookPage(companyID: companyID, part: p)
        }
    }
}

struct BusinessLookIntro: View {
    var onDone: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("This is how other players see you").mbText(.cardTitle, color: MB.ink)
            Text("Your name, colour, icon and banner show wherever players come across this business. Changing the look is free and does not affect sales. Only a new name costs money and customers.")
                .mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            Button("Got it", action: onDone)
                .buttonStyle(MBSecondaryButtonStyle(size: .small))
                .accessibilityIdentifier("business-look-intro-done")
        }
        .padding(MB.Space.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbGlassPanel()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("business-look-intro")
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
