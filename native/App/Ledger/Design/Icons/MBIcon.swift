import SwiftUI
import UIKit

/// The one icon vocabulary: an SF Symbol, or a drawn glyph where no symbol has the meaning.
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
    case eye
    case cloudOff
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
    case emptyRentals
    case emptyBasket
    case emptyPolicies
    case emptyVault
    case emptyMarketplace
    case emptyAuctions
    case emptyPortfolio
    case emptyExchange
    case emptyFriends

    /// The SF Symbol name, or nil for a drawn case.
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
        case .eye: return "eye"
        case .cloudOff: return "icloud.slash"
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
        default: return nil
        }
    }

    /// The `MBGlyph` path of a drawn case, or nil for an SF Symbol case.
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
        case .emptyRentals: return MBGlyph.emptyRentals
        case .emptyBasket: return MBGlyph.emptyBasket
        case .emptyPolicies: return MBGlyph.emptyPolicies
        case .emptyVault: return MBGlyph.emptyVault
        case .emptyMarketplace: return MBGlyph.emptyMarketplace
        case .emptyAuctions: return MBGlyph.emptyAuctions
        case .emptyPortfolio: return MBGlyph.emptyPortfolio
        case .emptyExchange: return MBGlyph.emptyExchange
        case .emptyFriends: return MBGlyph.emptyFriends
        default: return nil
        }
    }

    /// Maps an old path-string glyph to its icon; nil for any other string.
    init?(legacyGlyph path: String) {
        switch path {
        case Glyph.edit: self = .edit
        case Glyph.home: self = .home
        case Glyph.team: self = .team
        case Glyph.group: self = .group
        case Glyph.projects: self = .projects
        case Glyph.phone: self = .phone
        case Glyph.bank: self = .bank
        case Glyph.inbox: self = .inbox
        case Glyph.news: self = .newspaper
        case Glyph.stats: self = .stats
        case Glyph.goals: self = .flag
        case Glyph.world: self = .globe
        case Glyph.luxury: self = .diamond
        case Glyph.ventures: self = .rocket
        case Glyph.richList: self = .crown
        case Glyph.reports: self = .document
        case Glyph.achievements: self = .trophy
        case Glyph.settings: self = .settings
        case Glyph.hire: self = .plus
        case Glyph.market: self = .chartUp
        case Glyph.invest: self = .chartUp
        case Glyph.person: self = .person
        case Glyph.warning: self = .warning
        case Glyph.back: self = .back
        case Glyph.chevron: self = .chevron
        case Glyph.gym: self = .gym
        case Glyph.cafe: self = .cafe
        case Glyph.lock: self = .lock
        case Glyph.shopBag: self = .store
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
        Group {
            if let name = icon.symbol {
                Image(systemName: name)
                    .font(.system(size: size, weight: size >= 20 ? .light : .regular))
                    .symbolRenderingMode(.monochrome)
                    .foregroundStyle(color)
            } else if let path = icon.glyph {
                LedgerIcon(svg: path)
                    .stroke(color, style: StrokeStyle(lineWidth: size / 24 * MB.Stroke.icon, lineCap: .round, lineJoin: .round))
                    .frame(width: size, height: size)
            }
        }
        .accessibilityHidden(true)
    }
}
