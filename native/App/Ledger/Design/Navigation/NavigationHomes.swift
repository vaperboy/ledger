import Foundation

extension NavRoute {
    var canonical: NavRoute { self == .market ? .app(.market) : self }

    var homeTab: AppTab {
        switch self {
        case .company, .newCompany, .companyAt, .companyPart, .ops, .wardrobeBusiness, .dealerAddons, .companySettings,
             .hire, .companyShows, .workerHome, .abroad, .hireTalk, .tenderTalk, .contractTalk, .dealChat, .franchising, .app(.goals), .allCompanies:
            return .company
        case .entity, .entityOwners, .groupPage, .reviewTalk, .franchises:
            return .group
        case .plot, .buildProject, .building, .findLand, .landPlot, .rentPlot, .designBuilding, .extendBuilding, .whoBuilds, .rentBuilding, .rentPlaces, .cityPlace, .cityRecords, .cityLife, .cityStreet, .cityMeasures, .sharedBuild, .cityResidents, .ownBuilding, .tenants, .productionPlan, .factory, .house, .cityServices, .funding, .homesForSale, .homeOffer, .homeDesigns:
            return .build
        case .market, .gallery, .galleryStates, .galleryEmpire, .customise, .trophies,
             .loanTalk, .bankTransaction, .contract, .app, .appTab, .moneyTrouble, .stayListing, .bankLoans:
            return .phone
        case .box, .goldPacks:
            return .custom
        case .contractDeal(let purchase):
            return purchase.homeTab
        }
    }

    var lightsGroup: Bool {
        switch self {
        case .company, .companyAt, .companyPart, .ops, .hire, .companySettings, .wardrobeBusiness, .dealerAddons,
             .franchising, .abroad, .companyShows, .workerHome: return true
        default: return false
        }
    }

    var opensApp: Bool {
        switch self {
        case .app, .appTab, .stayListing: return true
        default: return false
        }
    }

    var opensBeforePhone: Bool {
        switch self {
        case .app(let app): return PhoneApp.everyday.contains(app)
        case .appTab(let tab): return PhoneApp.everyday.contains(tab.app)
        case .customise, .trophies, .loanTalk, .bankTransaction, .contractDeal, .contract, .moneyTrouble, .bankLoans: return true
        default: return false
        }
    }

    var ancestors: [NavRoute] {
        switch self {
        case .customise, .trophies: return [.app(.profile)]
        case .gallery: return [.app(.settings)]
        case .galleryStates, .galleryEmpire: return [.app(.settings), .gallery]
        case .loanTalk, .bankTransaction, .contract, .moneyTrouble, .bankLoans: return [.app(.bank)]
        default: return []
        }
    }

    private var crumb: String? {
        switch self {
        case .app(let app): return app.title
        case .appTab(let tab): return tab.app.title
        case .gallery: return "Gallery"
        default: return nil
        }
    }

    var trail: [String] { [canonical.homeTab.title] + ancestors.compactMap { (a: NavRoute) -> String? in a.crumb } }
}

extension NavRoute {
    var area: MBArea {
        switch canonical {
        case .app(let app): return app.area
        case .appTab(let tab): return tab.app.area
        case .loanTalk, .moneyTrouble, .bankLoans: return .finance
        default: return canonical.homeTab.area
        }
    }

    var coversTabBar: Bool {
        switch self {
        case .newCompany, .box: return true
        default: return false
        }
    }
}

extension NavRoute {
    var isFlowStep: Bool {
        switch self {
        case .findLand, .landPlot, .designBuilding, .extendBuilding, .whoBuilds, .contractDeal, .homeOffer, .homeDesigns, .stayListing: return true
        default: return false
        }
    }

    var phoneApp: PhoneApp? {
        switch self {
        case .app(let app): return app
        case .appTab(let tab): return tab.app
        case .market: return .market
        case .stayListing: return .airStay
        case .loanTalk, .bankTransaction, .contract, .moneyTrouble, .bankLoans: return .bank
        case .customise, .trophies: return .profile
        default: return nil
        }
    }

    var look: MBAppLook? {
        switch self {
        case .plot, .cityStreet: return .city
        case .findLand, .landPlot, .rentPlot, .rentPlaces, .cityPlace, .cityRecords, .cityLife, .cityStreet, .cityMeasures, .sharedBuild, .cityResidents, .ownBuilding, .tenants, .house, .cityServices, .homesForSale, .homeOffer, .homeDesigns: return .land
        case .designBuilding, .extendBuilding, .whoBuilds, .buildProject, .building, .rentBuilding, .productionPlan, .factory: return .blueprint
        case .contract, .contractDeal: return .contractPaper
        default: return phoneApp?.look
        }
    }

    var placeGround: MBPlaceGround? {
        if let phoneApp { return phoneApp.ground }
        return homeTab == .phone ? .phone : nil
    }
}

extension [NavRoute] {
    var look: MBAppLook { compactMap { (r: NavRoute) -> MBAppLook? in r.look }.last ?? .phoneHome }

    var placeGround: MBPlaceGround { compactMap { (r: NavRoute) -> MBPlaceGround? in r.placeGround }.last ?? .phone }
}

extension PhoneApp {
    var ground: MBPlaceGround {
        guard let picture = look.picture else { return .phone }
        return .picture(.file(picture))
    }
}

extension AppTab {
    var area: MBArea {
        switch self {
        case .company: return .company
        case .build: return .build
        case .group: return .group
        case .phone: return .phone
        case .custom: return .store
        }
    }

    var rootArea: MBArea { self == .company ? .home : area }
}

extension PhoneApp {
    var area: MBArea {
        switch self {
        case .bank, .market: return .finance
        default: return .phone
        }
    }
}
