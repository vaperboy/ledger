import SwiftUI
import GameCore
import Events
import Simulation

struct MBDecisionLook: Equatable, Sendable {
    var lead: MBEventLead? = nil
    var goldEdge: Bool = false
    var caption: String? = nil
    var band: String? = nil
    var intro: String? = nil
    var lines: [Int: String] = [:]
    var feel: MBFeel? = .cardLand
    var sound: MBSoundCue? = .toast

    static let plain = MBDecisionLook()
}

extension MBEvent.Tone {
    init(store tone: String) {
        switch tone {
        case "good", "g": self = .good
        case "bad", "b": self = .bad
        case "warn", "w": self = .warn
        case "info", "i": self = .info
        default: self = .neutral
        }
    }
}

enum MBDecisionEvents {
    nonisolated static func decisionLook(_ m: Message, _ e: GameEngine) -> MBDecisionLook? {
        let row = EventRows.row(EventFacts(message: m), state: e.state)
        if MBEventCatalog.spec(row).level == .alarm { return nil }
        var look = MBDecisionLook.plain
        let parts = m.from.split(separator: ",", maxSplits: 1).map { String($0).trimmingCharacters(in: .whitespaces) }
        let sender = parts.first ?? m.from
        func logo(_ name: String) -> MBArtKey? {
            ArtLibrary.logoKey(for: name).map { MBArtKey.cell(sheet: "logos", cell: $0) }
        }
        switch row {
        case .poachAttempt:
            let rival = m.title.hasSuffix(" wants to hire your manager") ? sender : (parts.count > 1 ? parts[1] : sender)
            look.lead = .portraitWithCrest(m.inboxFace(e).map { .face($0) }, crest: logo(rival))
        case .breakdown, .premisesDamage:
            var picture: MBArtKey? = nil
            if let co = e.state.company(m.companyID) {
                picture = .cell(sheet: "premises", cell: ArtLibrary.premisesKey(kind: e.data.catalog[co.type]?.premisesKind, squareMetres: nil, variant: co.id))
            }
            look.lead = .picture(picture)
            look.feel = .crack
            look.sound = .crack
        case .lawsuit:
            look.lead = .glyph(.gavel)
            look.feel = .gavel
            look.sound = .gavel
        case .offerReceived, .contractOffer, .rivalPriceCut, .rivalGroupMove:
            look.lead = .crest(logo(sender), greyed: false)
        case .stormComing:
            look.lead = .glyph(.storm)
            if MBEventCatalog.paintingExists("moment.storm") { look.band = "moment.storm" }
            look.feel = .rumble
            look.sound = .thunder
        case .countryEvent:
            look.lead = .glyph(.globe)
            look.feel = .rumble
            look.sound = .thunder
        case .shareholderQuestion:
            look.lead = .glyph(.boardTable)
        case .decisionStrategic:
            look.goldEdge = true
        case .decisionFollowUp:
            look.caption = "Follow-up"
        case .decisionPack:
            let sentences = m.body.components(separatedBy: ". ")
            if let hit = sentences.first(where: { $0.range(of: "insur", options: .caseInsensitive) != nil }) {
                look.caption = hit.trimmingCharacters(in: .whitespacesAndNewlines)
                look.intro = sentences.filter { $0 != hit }.joined(separator: ". ").trimmingCharacters(in: .whitespacesAndNewlines)
            }
        case .decisionFiller:
            look.feel = nil
            look.sound = nil
        case .decisionMisconduct:
            let body = m.body
            guard let first = body.range(of: "1) ") else { break }
            look.intro = String(body[body.startIndex..<first.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
            for i in 0..<m.options.count {
                guard let start = body.range(of: "\(i + 1)) ") else { continue }
                let end = body.range(of: "\(i + 2)) ", range: start.upperBound..<body.endIndex)?.lowerBound ?? body.endIndex
                look.lines[i] = String(body[start.upperBound..<end]).trimmingCharacters(in: .whitespacesAndNewlines)
            }
        default:
            break
        }
        if look.lead == nil {
            look.lead = .glyph((MBEventCatalog.family(eventID: m.eventID) ?? MBEventCatalog.spec(row).family).glyph)
        }
        return look
    }

    @MainActor
    static func build(_ row: EventRow, _ src: MBEventSource, _ ctx: MBEventContext) -> MBEvent? {
        switch row {
        case .decisionAnswered:
            guard case .answer(let m, _, let a, _) = src, !a.lines.isEmpty else { return nil }
            var e = MBEventKit.base(row, id: "answered-\(m.id)-\(ctx.absoluteDay)", ctx)
            e.level = .toast
            e.text = a.lines.joined(separator: " ")
            e.tone = a.good ? .good : .bad
            if abs(a.cashChange) >= 0.5 {
                e.amount = a.cashChange
                e.currencyCode = MBEventKit.code(ctx.engine.homeCurrency)
            }
            e.link = a.link?.route
            e.messageID = m.id
            e.feel = a.good ? .outcomeGood : .outcomeBad
            e.sound = a.good ? .outcomeGood : .outcomeBad
            e.face = MBEventKit.face(of: m, ctx)
            return e
        case .decisionExpired:
            guard case .journal(let j) = src else { return nil }
            let note = j.body.isEmpty ? j.title : j.body
            let found: Message? = EventRows.expiredTitle(note).flatMap { t in
                ctx.engine.state.messages.first { $0.title == t && $0.companyID == j.companyID }
            }
            if let found, ctx.engine.decisionChannel(found) == .home { return nil }
            var e = MBEventKit.base(row, id: "expired-\(MBEventKit.stableID(note))", ctx)
            e.level = .card
            e.tone = .bad
            e.lead = .glyph(.question)
            e.title = "No answer in time"
            e.text = note
            e.feel = .outcomeBad
            e.sound = .outcomeBad
            e.companyID = j.companyID == 0 ? nil : j.companyID
            if let found { e.action = .message(found.id) }
            return e
        case .managerHandled:
            guard case .message(let m) = src else { return nil }
            var e = MBEventKit.base(row, id: "handled-\(m.id)", ctx)
            e.level = .toast
            e.tone = .info
            e.title = m.title
            e.text = m.body
            e.face = MBEventKit.face(of: m, ctx)
            return e
        case .playerNotice, .actionRefused:
            guard case .notice(let title, let text, let tone, let link) = src else { return nil }
            var e = MBEventKit.base(row, id: "notice-\(MBEventKit.stableID(title + text))-\(ctx.absoluteDay)", ctx)
            e.level = .toast
            e.title = title
            e.text = text
            e.tone = MBEvent.Tone(store: tone)
            e.link = link
            return e
        case .lockedNotice:
            guard case .locked(let title, let text) = src else { return nil }
            var e = MBEventKit.base(row, id: "locked-\(MBEventKit.stableID(title))", ctx)
            e.level = .toast
            e.title = title
            e.text = text.components(separatedBy: "\n").first ?? text
            e.tone = .info
            e.feel = nil
            e.sound = nil
            return e
        case .otherNews:
            let id: Int
            let title: String
            let tone: String
            switch src {
            case .message(let m):
                id = m.id
                title = m.title
                tone = m.tone
            case .journal(let j):
                id = j.messageID
                title = j.title
                tone = j.tone
            default:
                return nil
            }
            var e = MBEventKit.base(row, id: "news-\(MBEventKit.stableID(title))-\(ctx.absoluteDay)", ctx)
            e.level = .toast
            e.tone = MBEvent.Tone(store: tone)
            e.text = title
            if MBEventKit.message(id, ctx) != nil { e.action = .message(id) }
            return e
        case .returnRecap:
            guard case .recap(let title, let lines) = src else { return nil }
            var e = MBEventKit.base(row, id: "recap-\(ctx.absoluteDay)", ctx)
            e.level = .card
            e.title = title
            e.text = lines.prefix(3).joined(separator: " · ")
            e.lead = .glyph(.calendar)
            return e
        default:
            return nil
        }
    }

    @MainActor
    static var samples: [MBEventSample] {
        func make(_ row: EventRow, _ name: String, level: MBEventLevel = .toast, title: String, text: String, tone: MBEvent.Tone, amount: Double? = nil,
                  lead: MBEventLead? = nil, feel: MBFeel? = nil, sound: MBSoundCue? = nil) -> MBEventSample {
            MBEventSample(row: row, name: name) {
                var e = MBEvent(id: "sample-" + name, level: level, family: .decision, title: title, text: text, amount: amount,
                                currencyCode: amount == nil ? nil : "GBP", tone: tone)
                e.row = row
                e.lead = lead
                e.feel = feel
                e.sound = sound
                return e
            }
        }
        return [
            make(.decisionAnswered, "decisionAnswered.good", title: "Hire her", text: "Maria Lopez joins Albion Ltd on Monday.", tone: .good, amount: -1_200, feel: .outcomeGood, sound: .outcomeGood),
            make(.decisionAnswered, "decisionAnswered.bad", title: "Refuse the offer", text: "Thomas Services walks away and your price drops.", tone: .bad, amount: -3_400, feel: .outcomeBad, sound: .outcomeBad),
            make(.decisionExpired, "decisionExpired", level: .card, title: "No answer in time", text: "No answer in time on \"Supplier price rise\" at Albion Ltd.", tone: .bad, lead: .glyph(.question), feel: .outcomeBad, sound: .outcomeBad),
            make(.managerHandled, "managerHandled", title: "Supplier price rise", text: "Maria Lopez chose: Accept the new price.", tone: .info),
            make(.actionRefused, "actionRefused", title: "Not enough cash", text: "Albion Ltd needs more cash for that.", tone: .bad),
            make(.playerNotice, "playerNotice", title: "Price saved", text: "The new price starts tomorrow.", tone: .good),
            make(.lockedNotice, "lockedNotice", title: "Locked", text: "Reach level 5 to open this.", tone: .info),
            make(.returnRecap, "returnRecap", level: .card, title: "While you were away", text: "3 sales days · 2 hires · 1 repair", tone: .neutral, lead: .glyph(.calendar)),
            make(.otherNews, "otherNews", title: "", text: "A new rate was set by the central bank.", tone: .neutral),
        ]
    }
}
