import Foundation

extension NavRoute {
    var canonical: NavRoute { self == .market ? .app(.market) : self }

    var homeTab: AppTab {
        switch self {
        case .company, .newCompany, .companyAt, .companyPart, .ops, .wardrobeBusiness, .dealerAddons, .companySettings,
             .hire, .abroad, .hireTalk, .tenderTalk, .contractTalk, .buyerTalk, .dealChat, .franchising:
            return .company
        case .entity, .reviewTalk, .franchises, .companiesForSale:
            return .group
        case .plot, .buildProject, .building:
            return .build
        case .market, .gallery, .galleryStates, .galleryEmpire, .saves, .customise, .trophies,
             .loanTalk, .bankTransaction, .app, .appTab:
            return .phone
        case .box, .storeShelf:
            return .custom
        }
    }

    var opensApp: Bool {
        switch self {
        case .app, .appTab: return true
        default: return false
        }
    }

    var opensBeforePhone: Bool {
        switch self {
        case .app(let app): return PhoneApp.everyday.contains(app)
        case .appTab(let tab): return PhoneApp.everyday.contains(tab.app)
        case .customise, .trophies, .saves, .loanTalk, .bankTransaction: return true
        default: return false
        }
    }

    var ancestors: [NavRoute] {
        switch self {
        case .customise, .trophies: return [.app(.profile)]
        case .saves, .gallery: return [.app(.settings)]
        case .galleryStates, .galleryEmpire: return [.app(.settings), .gallery]
        case .loanTalk, .bankTransaction: return [.app(.bank)]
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
        case .loanTalk: return .finance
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
