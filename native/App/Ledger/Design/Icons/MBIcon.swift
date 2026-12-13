import SwiftUI
import UIKit

enum MBIcon: String, CaseIterable {
    case edit
    case home
    case team
    case group
    case projects
    case phone
    case bank
    case inbox
    case newspaper
    case stats
    case flag
    case globe
    case diamond
    case crown
    case document
    case trophy
    case settings
    case plus
    case chartUp
    case person
    case warning
    case back
    case chevron
    case gym
    case cafe
    case store
    case close
    case minus
    case arrowRight
    case arrowUpRight
    case lock
    case info
    case check
    case question
    case personPlus
    case personMinus
    case eye
    case cloudOff
    case signature
    case wrench
    case storm
    case flame
    case cross
    case magnifier
    case hourglass
    case calendar
    case bell
    case cart
    case shield
    case gift
    case star
    case play
    case sound
    case haptic
    case bed
    case laptop
    case pin
    case unpin
    case list
    case exchange
    case unlock
    case sun
    case cloud
    case rain
    case snow
    case building
    case storefront
    case truck
    case sort
    case filter
    case more
    case tag
    case ledgerMark
    case rocket
    case coin
    case coinIn
    case coinOut
    case crest
    case gavel
    case scales
    case ballotBox
    case podium
    case dome
    case boardTable
    case handshake
    case stamp
    case till
    case forSale
    case lockedScreen
    case tornPaper
    case licence
    case chartDown
    case factory
    case emptyTray
    case brokenLink
    case emptySearch
    case contactless
    case emptyTeam
    case emptyApplicants
    case emptyContracts
    case emptyProjects
    case emptyLicences
    case emptyHome
    case emptyInbox
    case emptyReports
    case emptySeason
    case emptyCabinet
    case emptyEquipment
    case emptyShowroom
    case emptyYard
    case emptyPens
    case emptyCompanyGone
    case emptyProducts
    case emptyCustomers
    case emptyGroup
    case emptyBoardroom
    case emptyNetwork
    case emptyFranchise
    case emptySupply
    case emptyPartners
    case emptyStatements
    case emptyLoans
    case emptyActivity
    case emptyDesk
    case emptyNews
    case emptyReviews
    case emptyRentals
    case emptyBasket
    case emptyPolicies
    case emptyVault
    case emptyMarketplace
    case emptyAuctions
    case emptyPortfolio
    case emptyExchange
    case emptyFriends
    case accounting
    case adminKey
    case airStay
    case arrowIn
    case atlas
    case auctionGavel
    case civicDome
    case clock
    case deskNotebook
    case exit
    case marketplace
    case opsBox
    case opsWrench
    case ovCalendar
    case ovCoin
    case ovShield
    case people
    case rankPodium
    case ring
    case rivalsFlag
    case save
    case search
    case suppliers
    case techPro
    case chevronUpChevronDown
    case sparkles
    case xmarkCircle
    case grid

    static let emptyDrawings: Set<MBIcon> = [
        .emptyHome,
        .emptyInbox,
        .emptyReports,
        .emptySeason,
        .emptyCabinet,
        .emptyEquipment,
        .emptyShowroom,
        .emptyYard,
        .emptyPens,
        .emptyCompanyGone,
        .emptyProducts,
        .emptyCustomers,
        .emptyGroup,
        .emptyBoardroom,
        .emptyNetwork,
        .emptyFranchise,
        .emptySupply,
        .emptyPartners,
        .emptyStatements,
        .emptyLoans,
        .emptyActivity,
        .emptyDesk,
        .emptyNews,
        .emptyReviews,
        .emptyRentals,
        .emptyBasket,
        .emptyPolicies,
        .emptyVault,
        .emptyMarketplace,
        .emptyAuctions,
        .emptyPortfolio,
        .emptyExchange,
        .emptyFriends,
        .emptyTeam,
        .emptyApplicants,
        .emptyContracts,
        .emptyProjects,
        .emptyLicences,
    ]

    var viewBox: CGSize {
        Self.emptyDrawings.contains(self) ? CGSize(width: 120, height: 80) : CGSize(width: 24, height: 24)
    }

    var symbol: String? {
        switch self {
        case .edit: return "pencil"
        case .home: return "house"
        case .team: return "person.2"
        case .group: return "square.stack.3d.up"
        case .projects: return "hammer"
        case .phone: return "iphone"
        case .bank: return "building.columns"
        case .inbox: return "tray"
        case .newspaper: return "newspaper"
        case .stats: return "chart.bar"
        case .flag: return "flag"
        case .globe: return "globe"
        case .diamond: return "diamond"
        case .crown: return "crown"
        case .document: return "doc.text"
        case .trophy: return "trophy"
        case .settings: return "gearshape"
        case .plus: return "plus"
        case .chartUp: return "chart.line.uptrend.xyaxis"
        case .person: return "person"
        case .warning: return "exclamationmark.triangle"
        case .back: return "chevron.left"
        case .chevron: return "chevron.right"
        case .gym: return "dumbbell"
        case .cafe: return "cup.and.saucer"
        case .store: return "bag"
        case .close: return "xmark"
        case .minus: return "minus"
        case .arrowRight: return "arrow.right"
        case .arrowUpRight: return "arrow.up.right"
        case .lock: return "lock"
        case .info: return "info.circle"
        case .check: return "checkmark"
        case .question: return "questionmark.circle"
        case .personPlus: return "person.badge.plus"
        case .personMinus: return "person.badge.minus"
        case .eye: return "eye"
        case .cloudOff: return "icloud.slash"
        case .signature: return "signature"
        case .wrench: return "wrench.and.screwdriver"
        case .storm: return "cloud.bolt.rain"
        case .flame: return "flame"
        case .cross: return "cross.case"
        case .magnifier: return "magnifyingglass"
        case .hourglass: return "hourglass"
        case .calendar: return "calendar"
        case .bell: return "bell"
        case .cart: return "cart"
        case .shield: return "shield"
        case .gift: return "gift"
        case .star: return "star"
        case .play: return "play.fill"
        case .sound: return "speaker.wave.2"
        case .haptic: return "iphone.radiowaves.left.and.right"
        case .bed: return "bed.double"
        case .laptop: return "laptopcomputer"
        case .pin: return "pin"
        case .unpin: return "pin.slash"
        case .list: return "list.bullet"
        case .exchange: return "building.columns"
        case .unlock: return "lock.open"
        case .sun: return "sun.max"
        case .cloud: return "cloud"
        case .rain: return "cloud.rain"
        case .snow: return "snowflake"
        case .building: return "building.2"
        case .storefront: return "storefront"
        case .truck: return "box.truck"
        case .sort: return "arrow.up.arrow.down"
        case .filter: return "line.3.horizontal.decrease"
        case .more: return "ellipsis"
        case .tag: return "tag"
        case .chevronUpChevronDown: return "chevron.up.chevron.down"
        case .sparkles: return "sparkles"
        case .xmarkCircle: return "xmark.circle"
        case .grid: return "square.grid.2x2"
        default: return nil
        }
    }

    var glyph: String? {
        switch self {
        case .ledgerMark: return MBGlyph.ledgerMark
        case .rocket: return MBGlyph.rocket
        case .coin: return MBGlyph.coin
        case .coinIn: return MBGlyph.coinIn
        case .coinOut: return MBGlyph.coinOut
        case .crest: return MBGlyph.crest
        case .gavel: return MBGlyph.gavel
        case .scales: return MBGlyph.scales
        case .ballotBox: return MBGlyph.ballotBox
        case .podium: return MBGlyph.podium
        case .dome: return MBGlyph.dome
        case .boardTable: return MBGlyph.boardTable
        case .handshake: return MBGlyph.handshake
        case .stamp: return MBGlyph.stamp
        case .till: return MBGlyph.till
        case .forSale: return MBGlyph.forSale
        case .lockedScreen: return MBGlyph.lockedScreen
        case .tornPaper: return MBGlyph.tornPaper
        case .licence: return MBGlyph.licence
        case .chartDown: return MBGlyph.chartDown
        case .factory: return MBGlyph.factory
        case .emptyTray: return MBGlyph.emptyTray
        case .brokenLink: return MBGlyph.brokenLink
        case .emptySearch: return MBGlyph.emptySearch
        case .contactless: return MBGlyph.contactless
        case .emptyTeam: return MBGlyph.emptyTeam
        case .emptyApplicants: return MBGlyph.emptyApplicants
        case .emptyContracts: return MBGlyph.emptyContracts
        case .emptyProjects: return MBGlyph.emptyProjects
        case .emptyLicences: return MBGlyph.emptyLicences
        case .emptyHome: return MBGlyph.emptyHome
        case .emptyInbox: return MBGlyph.emptyInbox
        case .emptyReports: return MBGlyph.emptyReports
        case .emptySeason: return MBGlyph.emptySeason
        case .emptyCabinet: return MBGlyph.emptyCabinet
        case .emptyEquipment: return MBGlyph.emptyEquipment
        case .emptyShowroom: return MBGlyph.emptyShowroom
        case .emptyYard: return MBGlyph.emptyYard
        case .emptyPens: return MBGlyph.emptyPens
        case .emptyCompanyGone: return MBGlyph.emptyCompanyGone
        case .emptyProducts: return MBGlyph.emptyProducts
        case .emptyCustomers: return MBGlyph.emptyCustomers
        case .emptyGroup: return MBGlyph.emptyGroup
        case .emptyBoardroom: return MBGlyph.emptyBoardroom
        case .emptyNetwork: return MBGlyph.emptyNetwork
        case .emptyFranchise: return MBGlyph.emptyFranchise
        case .emptySupply: return MBGlyph.emptySupply
        case .emptyPartners: return MBGlyph.emptyPartners
        case .emptyStatements: return MBGlyph.emptyStatements
        case .emptyLoans: return MBGlyph.emptyLoans
        case .emptyActivity: return MBGlyph.emptyActivity
        case .emptyDesk: return MBGlyph.emptyDesk
        case .emptyNews: return MBGlyph.emptyNews
        case .emptyReviews: return MBGlyph.emptyReviews
        case .emptyRentals: return MBGlyph.emptyRentals
        case .emptyBasket: return MBGlyph.emptyBasket
        case .emptyPolicies: return MBGlyph.emptyPolicies
        case .emptyVault: return MBGlyph.emptyVault
        case .emptyMarketplace: return MBGlyph.emptyMarketplace
        case .emptyAuctions: return MBGlyph.emptyAuctions
        case .emptyPortfolio: return MBGlyph.emptyPortfolio
        case .emptyExchange: return MBGlyph.emptyExchange
        case .emptyFriends: return MBGlyph.emptyFriends
        case .accounting: return MBGlyph.accounting
        case .adminKey: return MBGlyph.adminKey
        case .airStay: return MBGlyph.airStay
        case .arrowIn: return MBGlyph.arrowIn
        case .atlas: return MBGlyph.atlas
        case .auctionGavel: return MBGlyph.auctionGavel
        case .civicDome: return MBGlyph.civicDome
        case .clock: return MBGlyph.clock
        case .deskNotebook: return MBGlyph.deskNotebook
        case .exit: return MBGlyph.exit
        case .marketplace: return MBGlyph.marketplace
        case .opsBox: return MBGlyph.opsBox
        case .opsWrench: return MBGlyph.opsWrench
        case .ovCalendar: return MBGlyph.ovCalendar
        case .ovCoin: return MBGlyph.ovCoin
        case .ovShield: return MBGlyph.ovShield
        case .people: return MBGlyph.people
        case .rankPodium: return MBGlyph.rankPodium
        case .ring: return MBGlyph.ring
        case .rivalsFlag: return MBGlyph.rivalsFlag
        case .save: return MBGlyph.save
        case .search: return MBGlyph.search
        case .suppliers: return MBGlyph.suppliers
        case .techPro: return MBGlyph.techPro
        default: return nil
        }
    }

    init?(path: String) {
        switch path {
        case MBGlyph.edit: self = .edit
        case MBGlyph.home: self = .home
        case MBGlyph.team: self = .team
        case MBGlyph.group: self = .group
        case MBGlyph.projects: self = .projects
        case MBGlyph.phone: self = .phone
        case MBGlyph.bank: self = .bank
        case MBGlyph.inbox: self = .inbox
        case MBGlyph.news: self = .newspaper
        case MBGlyph.stats: self = .stats
        case MBGlyph.goals: self = .flag
        case MBGlyph.world: self = .globe
        case MBGlyph.luxury: self = .diamond
        case MBGlyph.ventures: self = .rocket
        case MBGlyph.richList: self = .crown
        case MBGlyph.reports: self = .document
        case MBGlyph.achievements: self = .trophy
        case MBGlyph.settings: self = .settings
        case MBGlyph.hire: self = .plus
        case MBGlyph.market: self = .chartUp
        case MBGlyph.invest: self = .chartUp
        case MBGlyph.person: self = .person
        case MBGlyph.warning: self = .warning
        case MBGlyph.back: self = .back
        case MBGlyph.chevron: self = .chevron
        case MBGlyph.gym: self = .gym
        case MBGlyph.cafe: self = .cafe
        case MBGlyph.lock: self = .lock
        case MBGlyph.shopBag: self = .store
        default: return nil
        }
    }
}

struct MBIconView: View {
    let icon: MBIcon
    let size: CGFloat
    let color: Color

    init(_ icon: MBIcon, size: CGFloat, color: Color) {
        self.icon = icon
        self.size = size
        self.color = color
    }

    var body: some View {
        if size >= MBIconArt.minimumSize, let url = ArtIndex.url(MBIconArt.stem(icon)) {
            ArtImage(source: .file(url), size: CGSize(width: size, height: size), contentMode: .fit, shape: .rounded(0)) { symbol }
                .accessibilityHidden(true)
        } else {
            symbol
        }
    }

    private var symbol: some View {
        Group {
            if let name = icon.symbol {
                Image(systemName: name)
                    .font(.system(size: size, weight: size >= 20 ? .light : .regular))
                    .symbolRenderingMode(.monochrome)
                    .foregroundStyle(color)
            } else if icon.glyph != nil {
                MBGlyphShape(icon: icon)
                    .stroke(color, style: StrokeStyle(lineWidth: MB.Stroke.icon * size / icon.viewBox.height, lineCap: .round, lineJoin: .round))
                    .frame(width: size * icon.viewBox.width / icon.viewBox.height, height: size)
            }
        }
        .accessibilityHidden(true)
    }
}

enum MBIconArt {
    static let minimumSize: CGFloat = 24

    static func stem(_ icon: MBIcon) -> String { "icon.mb." + icon.rawValue }
}

struct MBSymbolView: View {
    let name: String
    let size: CGFloat?
    let weight: Font.Weight

    init(_ name: String, size: CGFloat? = nil, weight: Font.Weight = .regular) {
        self.name = name
        self.size = size
        self.weight = weight
    }

    var body: some View {
        if let size {
            Image(systemName: name).font(.system(size: size, weight: weight))
        } else {
            Image(systemName: name)
        }
    }
}
