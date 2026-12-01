import SwiftUI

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

struct MBEventChoice: Equatable, Sendable {
    var title: String
    var amount: Double?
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
    var layout: String? = nil
    var seal: String? = nil
    var painting: String? = nil
    var feel: MBFeel? = nil
    var sound: MBSoundCue? = nil
    var link: NavRoute? = nil
    var choices: [MBEventChoice] = []
    var messageID: Int? = nil
    var tone: Tone = .neutral
    var isLarge: Bool = false

    static func toast(_ text: String, title: String = "", tone: Tone, amount: Double? = nil, link: NavRoute? = nil) -> MBEvent {
        MBEvent(id: UUID().uuidString, level: .toast, family: .decision, title: title, text: text, amount: amount, link: link, tone: tone)
    }

    var spoken: String { title.isEmpty ? text : title + ". " + text }
}
