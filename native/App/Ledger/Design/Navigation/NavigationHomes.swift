import Foundation

extension NavRoute {
    var canonical: NavRoute { self == .market ? .app(.market) : self }

    var homeTab: AppTab {
        switch self {
        case .company, .newCompany, .companyAt, .companyPart, .ops, .companyCustomise, .dealerAddons, .companySettings,
             .hire, .abroad, .hireTalk, .tenderTalk, .contractTalk, .buyerTalk, .dealChat, .franchising, .supplier, .supplierOwner:
            return .company
        case .entity, .suppliers, .chain, .reviewTalk, .franchises, .companiesForSale:
            return .group
        case .startup:
            return .projects
        case .market, .gallery, .galleryStates, .galleryEmpire, .saves, .cabinet, .customise, .trophies,
             .bankerTalk, .loanTalk, .app, .appTab:
            return .phone
        case .box, .storeShelf:
            return .custom
        }
    }

    var opensBeforePhone: Bool {
        switch self {
        case .app(let app): return PhoneApp.everyday.contains(app)
        case .appTab(let tab): return PhoneApp.everyday.contains(tab.app)
        case .cabinet, .customise, .trophies, .saves, .loanTalk, .bankerTalk: return true
        default: return false
        }
    }

    var ancestors: [NavRoute] {
        switch self {
        case .cabinet, .customise, .trophies: return [.app(.profile)]
        case .saves, .gallery: return [.app(.settings)]
        case .galleryStates, .galleryEmpire: return [.app(.settings), .gallery]
        case .loanTalk, .bankerTalk: return [.app(.bank)]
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
