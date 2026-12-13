import SwiftUI
import Simulation

enum MBEventLevel: Int, Sendable {
    case toast, card, moment, alarm
}

enum MBEventFamily: String, Sendable {
    case decision, moneyIn, moneyOut, personJoins, personLeaves, dealSigned, dealLost
    case breaks, law, debt, rival, weather, economy, reward, board

    var tone: Color {
        switch self {
        case .decision, .board: return MB.brass
        case .moneyIn, .personJoins: return MB.gain
        case .moneyOut, .personLeaves, .debt: return MB.loss
        case .dealSigned, .reward: return MB.brassHi
        case .dealLost: return MB.inkSoft
        case .breaks, .rival: return MB.caution
        case .law, .weather, .economy: return MB.info
        }
    }

    var glyph: MBIcon {
        switch self {
        case .decision: return .question
        case .moneyIn: return .coinIn
        case .moneyOut: return .coinOut
        case .personJoins: return .personPlus
        case .personLeaves: return .personMinus
        case .dealSigned: return .signature
        case .dealLost: return .tornPaper
        case .breaks: return .wrench
        case .law: return .gavel
        case .debt: return .bank
        case .rival: return .flag
        case .weather: return .storm
        case .economy: return .globe
        case .reward: return .trophy
        case .board: return .boardTable
        }
    }
}

enum MBMomentLayout: String, Equatable, Sendable {
    case contract, tender, sale, listing, exit, trophy, threshold, rank
}

enum MBEventAction: Equatable, Sendable {
    case answer(messageID: Int, option: Int)
    case route(NavRoute)
    case company(Int, CompanySection?)
    case groupEntity(companyID: Int, section: String)
    case bank(BankTab)
    case message(Int)
    case app(PhoneApp)
    case unlock(UnlockPrompt)
    case dismiss
}

struct MBEventChoice: Equatable, Sendable {
    enum Style: Equatable, Sendable { case primary, secondary, hold }

    var title: String
    var amount: Double?
    var id: Int = 0
    var style: Style = .secondary
    var action: MBEventAction = .dismiss
}

enum MBEventLead: Equatable, Sendable {
    case glyph(MBIcon)
    case portrait(MBArtKey?, size: MBPortrait.Size, leaving: Bool)
    case portraitWithCrest(MBArtKey?, crest: MBArtKey?)
    case crest(MBArtKey?, greyed: Bool)
    case crestPair(MBArtKey?, MBArtKey?)
    case picture(MBArtKey?)
}

enum MBMomentFigure: Equatable, Sendable {
    case money(Double, currencyCode: String)
    case rank(Int)
    case count(Int, unit: String)
    case level(Int)
    case words(String)
    case none
}

struct MBMomentContent: Equatable, Sendable {
    struct Term: Equatable, Sendable {
        var done: Int
        var total: Int
    }

    var tag: String = ""
    var headline: String = ""
    var leftName: String = ""
    var leftRole: String = ""
    var rightName: String? = nil
    var rightRole: String? = nil
    var rightIcon: MBIcon? = nil
    var centerArt: MBArtKey? = nil
    var centerText: String? = nil
    var figureLabel: String = ""
    var figure: MBMomentFigure = .none
    var perLine: String? = nil
    var rewardGold: Int? = nil
    var rewardOutfit: String? = nil
    var wellLeft: String = ""
    var wellRight: String = ""
    var term: Term? = nil
    var copy: String = ""
    var bold: [String] = []
    var landFeel: MBFeel = .sealThud
    var landSounds: [MBSoundCue] = [.stamp]
    var pages: [MBMomentContent] = []
    var closingList: [String] = []

    var hasReward: Bool { rewardGold != nil || rewardOutfit != nil }

    var isCompact: Bool {
        if hasReward { return true }
        if case .words = figure { return true }
        return false
    }

    var hasWell: Bool { !wellLeft.isEmpty || !wellRight.isEmpty || term != nil }

    var cardHeight: CGFloat {
        if !hasWell && !hasReward { return (perLine != nil ? 222 : 206) + 16 }
        if !isCompact { return 346 }
        return wellOffset + 58 + 16
    }

    var wellOffset: CGFloat {
        if !isCompact { return 272 }
        if hasReward { return 274 }
        return perLine != nil ? 222 : 206
    }

    static func plain(_ e: MBEvent, date: String) -> MBMomentContent {
        let label: String
        switch e.layout {
        case .contract: label = "Contract value"
        case .tender: label = "Award value"
        case .sale: label = "Sale price"
        case .listing: label = "Value at listing"
        case .exit: label = "Your stake pays"
        case .trophy: label = "Reward"
        case .threshold: label = "Net worth"
        case .rank: label = "Level reached"
        case nil: label = ""
        }
        let figure: MBMomentFigure
        if let amount = e.amount, let code = e.currencyCode {
            figure = .money(amount, currencyCode: code)
        } else {
            figure = .none
        }
        return MBMomentContent(
            tag: (e.seal ?? e.title) + " · " + date,
            headline: e.title,
            leftName: "You",
            figureLabel: label,
            figure: figure,
            copy: e.text
        )
    }
}

struct MBAlarmContent: Equatable, Sendable {
    struct Ring: Equatable, Sendable {
        var fraction: Double
        var label: String
    }

    struct Tally: Equatable, Sendable {
        var yes: Double
        var no: Double
    }

    struct Vote: Equatable, Sendable {
        var label: String
        var count: Int
    }

    var glyph: MBIcon
    var costLabel: String = "What it costs"
    var cost: Double? = nil
    var costSuffix: String? = nil
    var paragraph: String = ""
    var ring: Ring? = nil
    var portraits: [MBArtKey] = []
    var tally: Tally? = nil
    var votes: [Vote] = []
    var seal: String? = nil
    var picture: MBArtKey? = nil
}

struct MBTeamStrip: Equatable, Sendable {
    var faces: [MBArtKey?]
    var countBefore: Int
    var countAfter: Int
    var wageBefore: Double
    var wageAfter: Double
    var currencyCode: String
}

struct MBEventPill: Equatable, Sendable {
    var text: String
    var up: Bool?
}

enum MBCashStage: Int, Equatable, Sendable {
    case ok, low, critical
}

enum MBGridEffect: Equatable, Sendable {
    case alarmStrike(companyID: Int?, started: Date)
    case powerDown(started: Date)
}

struct MBEvent: Identifiable, Equatable, Sendable {
    enum Tone: Sendable { case good, bad, warn, info, neutral }

    var id: String = UUID().uuidString
    var level: MBEventLevel
    var family: MBEventFamily
    var title: String
    var text: String
    var amount: Double? = nil
    var currencyCode: String? = nil
    var companyID: Int? = nil
    var face: MBArtKey? = nil
    var crest: MBArtKey? = nil
    var layout: MBMomentLayout? = nil
    var seal: String? = nil
    var painting: String? = nil
    var feel: MBFeel? = nil
    var sound: MBSoundCue? = nil
    var link: NavRoute? = nil
    var choices: [MBEventChoice] = []
    var messageID: Int? = nil
    var tone: Tone = .neutral
    var isLarge: Bool = false
    var row: EventRow? = nil
    var action: MBEventAction? = nil
    var lead: MBEventLead? = nil
    var goldEdge: Bool = false
    var caption: String? = nil
    var moment: MBMomentContent? = nil
    var alarm: MBAlarmContent? = nil
    var team: MBTeamStrip? = nil
    var pill: MBEventPill? = nil
    var size: MBMoneySize? = nil
    var arrivedDay: Int = 0
    var persists: Bool = false
    var cueTwice: Bool = false

    static func toast(_ text: String, title: String = "", tone: Tone, amount: Double? = nil, link: NavRoute? = nil) -> MBEvent {
        MBEvent(id: UUID().uuidString, level: .toast, family: .decision, title: title, text: text, amount: amount, link: link, tone: tone)
    }

    var spoken: String { title.isEmpty ? text : title + ". " + text }
}
