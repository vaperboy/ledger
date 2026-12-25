import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

struct OpsPageDestination: View {
    @Environment(GameStore.self) var store
    @Environment(\.dismiss) private var dismiss
    var part: OpsPart
    var companyID: Int

    var body: some View {
        if let e = store.engine, let co = e.state.company(companyID) {
            page(e, co)
                .modifier(CompanyColours(companyID: companyID))
        } else {
            MBEmptyState(drawing: .emptyCompanyGone, title: "This company no longer exists.", actionTitle: "Back", action: { dismiss() })
                .frame(maxWidth: .infinity, minHeight: 360)
                .padding(.top, MB.Space.xxl)
                .accessibilityIdentifier("empty-companyGone")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .mbScreen(title: "Company")
        }
    }

    @ViewBuilder private func page(_ e: GameEngine, _ co: Company) -> some View {
        switch part {
        case .premises: premisesPage(e, co)
        case .equipment: CompanyEquipmentScreen(companyID: co.id)
        case .licences: licencesPage(e, co)
        }
    }

    private func licencesPage(_ e: GameEngine, _ co: Company) -> some View {
        let lines: [LicenceLine] = store.summary("licences.\(co.id)") {
            LicencesSummary(lines: $0.licences(companyID: co.id))
        }?.lines ?? []
        return MBScroll(lazy: false) { CompanyLicences(engine: e, company: co) }
            .mbScreen(title: "Licences", subtitle: LicenceWords.held(lines))
    }

    @ViewBuilder private func premisesPage(_ e: GameEngine, _ co: Company) -> some View {
        if e.tradeInfo(companyID: co.id)?.family == "rent" {
            CompanyProperties(engine: e, company: co).mbScreen(title: "Properties", subtitle: co.name)
        } else if e.locationLines(companyID: co.id).isEmpty {
            VStack(spacing: MB.Space.s) {
                MBEmptyState.nothingYet(title: "Premises are in AirStay", actionTitle: "Find a place in AirStay", action: { store.openAirStay(companyID: co.id) })
                CompanyCentreLink(cityID: co.cityID).padding(.horizontal, MB.Space.page)
            }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .mbScreen(title: "Places", subtitle: co.name)
        } else {
            MBScroll(lazy: false) {
                BusinessLocationsSection(companyID: co.id, page: true)
                CompanyCentreLink(cityID: co.cityID)
            }
                .mbScreen(title: "Places", subtitle: co.name)
        }
    }
}

struct CompanyPageArt<Art: View>: View {
    var height: CGFloat = 200
    @ViewBuilder var art: Art

    var body: some View {
        Color.clear
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .overlay { art }
            .clipped()
            .mask(LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: 0.6), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom))
            .padding(.horizontal, -MB.Space.page)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

struct CompanyTradeScene: View {
    var tradeID: String
    var fallback: MBArtKey
    var height: CGFloat = 240
    @State private var image: CGImage?

    var body: some View {
        CompanyPageArt(height: height) {
            if let image {
                Image(decorative: image, scale: 1).resizable().scaledToFit()
            } else {
                MBArt(fallback, contentMode: .fit)
            }
        }
        .task(id: tradeID) {
            guard let art = PremisesArt.scene(trade: tradeID) else {
                image = nil
                return
            }
            image = await Task.detached { SpriteShelf.shared.image(art, pixels: 1200) }.value
        }
    }
}

struct CompanyColours: ViewModifier {
    @Environment(GameStore.self) private var store
    let companyID: Int

    static func look(_ e: GameEngine, _ companyID: Int) -> MBAppLook? {
        guard let co = e.state.company(companyID) else { return nil }
        return CompanyPalette.of(hue: e.companyStyle(companyID: companyID).theme, tradeID: co.type).appLook
    }

    func body(content: Content) -> some View {
        content.mbPhoneStyle(store.engine.flatMap { (e: GameEngine) -> MBAppLook? in Self.look(e, companyID) })
    }
}
