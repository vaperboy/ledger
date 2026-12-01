import Foundation
import GameCore
import Simulation

@MainActor
enum MBLawEvents {
    private struct Parts {
        var id: String
        var title: String
        var body: String
        var companyID: Int
        var message: Message?
        var isNote: Bool
    }

    private static func parts(_ src: MBEventSource, _ ctx: MBEventContext) -> Parts? {
        switch src {
        case .message(let m):
            return Parts(id: "msg-\(m.id)", title: m.title, body: m.body, companyID: m.companyID, message: m, isNote: false)
        case .journal(let j):
            if j.kind == .message {
                return Parts(id: "msg-\(j.messageID)", title: j.title, body: j.body, companyID: j.companyID, message: MBEventKit.message(j.messageID, ctx), isNote: false)
            }
            let text = j.body.isEmpty ? j.title : j.body
            return Parts(id: "note-" + MBEventKit.stableID(text) + "-\(ctx.engine.state.week)", title: j.title, body: text, companyID: j.companyID, message: nil, isNote: true)
        default:
            return nil
        }
    }

    static func build(_ row: EventRow, _ src: MBEventSource, _ ctx: MBEventContext) -> MBEvent? {
        guard let p = parts(src, ctx) else { return nil }
        let isQuestion = p.message.map { $0.status == "open" && !$0.options.isEmpty } ?? false
        let body = ctx.engine.displayText(p.body, companyID: p.companyID)
        let currency = MBEventKit.currency(ctx, companyID: p.companyID)
        var e = MBEventKit.base(row, id: p.id, ctx)
        e.messageID = p.message?.id
        e.companyID = p.companyID == 0 ? nil : p.companyID
        switch row {
        case .taxAudit, .inspectionFine, .tradeAssociation, .courtWon, .rulesFavour:
            if isQuestion { return nil }
            e.title = p.isNote && row == .courtWon ? "Case won" : ctx.engine.displayText(p.title, companyID: p.companyID)
            e.text = body
            e.lead = .glyph(.gavel)
            e.link = p.companyID == 0 ? nil : .company(p.companyID)
            if row == .courtWon || row == .rulesFavour {
                e.tone = .good
                e.feel = .outcomeGood
                e.sound = .outcomeGood
            }
            if row == .taxAudit || row == .inspectionFine || row == .tradeAssociation {
                if let a = MBEventKit.amount(in: body, currency: currency) {
                    e.amount = -abs(a)
                    e.currencyCode = MBEventKit.code(currency)
                } else if row == .taxAudit {
                    e.tone = .good
                    e.feel = .outcomeGood
                    e.sound = .outcomeGood
                    e.painting = nil
                }
            }
            return e
        case .courtLost, .suedByParty, .investigation, .scandal, .competitionAuthority, .antitrust, .licenceReview, .dirtyTrick:
            e.title = ctx.engine.displayText(p.title, companyID: p.companyID)
            e.text = body
            if p.companyID != 0 { e.crest = MBEventKit.companyCrest(ctx, p.companyID) }
            var alarm = MBAlarmContent(glyph: glyph(row))
            alarm.paragraph = body
            var costText = body
            if row == .suedByParty, let r = body.range(of: "claim") { costText = String(body[r.upperBound...]) }
            switch row {
            case .courtLost, .suedByParty, .scandal, .competitionAuthority, .dirtyTrick:
                if let a = MBEventKit.amount(in: costText, currency: currency) { alarm.cost = abs(a) }
            default:
                break
            }
            e.alarm = alarm
            e.currencyCode = MBEventKit.code(currency)
            let wantsChoices = row == .suedByParty || row == .antitrust || row == .licenceReview
            if wantsChoices, let m = p.message, !m.options.isEmpty {
                e.choices = MBEventKit.choices(of: m, ctx)
            } else {
                var list: [MBEventChoice] = []
                if p.companyID != 0 {
                    list.append(MBEventChoice(title: "Open the company", style: .secondary, action: .company(p.companyID, nil)))
                }
                list.append(MBEventChoice(title: "Understood", style: .primary, action: .dismiss))
                e.choices = list
            }
            return e
        default:
            return nil
        }
    }

    private static func glyph(_ row: EventRow) -> MBIcon {
        switch row {
        case .investigation, .dirtyTrick: return .magnifier
        case .scandal: return .newspaper
        case .competitionAuthority, .antitrust: return .scales
        case .licenceReview: return .licence
        default: return .gavel
        }
    }

    private static func sample(_ row: EventRow, title: String, text: String, amount: Double? = nil, tone: MBEvent.Tone = .neutral) -> MBEvent {
        let spec = MBEventCatalog.spec(row)
        var e = MBEvent(id: "sample-" + row.rawValue, level: spec.level, family: spec.family, title: title, text: text)
        e.row = row
        e.feel = spec.feel
        e.sound = spec.sound
        e.painting = spec.painting.flatMap { MBEventCatalog.paintingExists($0) ? $0 : nil }
        e.lead = .glyph(spec.glyph ?? spec.family.glyph)
        e.crest = .file("trade.cafe")
        e.companyID = 1
        e.currencyCode = "GBP"
        e.amount = amount
        e.tone = tone
        if spec.level == .alarm {
            var alarm = MBAlarmContent(glyph: glyph(row))
            alarm.paragraph = text
            alarm.cost = amount.map { abs($0) }
            e.alarm = alarm
            e.amount = nil
            e.choices = [
                MBEventChoice(title: "Open the company", style: .secondary, action: .company(1, nil)),
                MBEventChoice(title: "Understood", style: .primary, action: .dismiss)
            ]
        } else {
            e.lead = .glyph(.gavel)
            e.link = .company(1)
        }
        return e
    }

    static let samples: [MBEventSample] = [
        MBEventSample(row: .taxAudit, name: "taxAudit") {
            sample(.taxAudit, title: "Tax audit", text: "The tax office found unpaid duty at Albion Ltd. Fine: \u{00A3}8,000.", amount: -8000)
        },
        MBEventSample(row: .inspectionFine, name: "inspectionFine") {
            sample(.inspectionFine, title: "Inspection fine", text: "An inspector fined Albion Ltd \u{00A3}2,400 for a safety breach.", amount: -2400)
        },
        MBEventSample(row: .lawsuit, name: "lawsuit") {
            sample(.lawsuit, title: "Lawsuit", text: "Thomas Services is suing Albion Ltd over a broken contract.")
        },
        MBEventSample(row: .courtWon, name: "courtWon") {
            sample(.courtWon, title: "Case won", text: "The court ruled for Albion Ltd. The claim was dismissed.", tone: .good)
        },
        MBEventSample(row: .courtLost, name: "courtLost") {
            sample(.courtLost, title: "You lost against a former supplier", text: "The court ordered Albion Ltd to pay \u{00A3}42,000.", amount: 42000)
        },
        MBEventSample(row: .suedByParty, name: "suedByParty") {
            sample(.suedByParty, title: "Sued by Thomas Services", text: "Thomas Services filed a claim of \u{00A3}15,000 against Albion Ltd.", amount: 15000)
        },
        MBEventSample(row: .investigation, name: "investigation") {
            sample(.investigation, title: "Investigation opened", text: "Regulators opened an investigation into Albion Ltd.")
        },
        MBEventSample(row: .scandal, name: "scandal") {
            sample(.scandal, title: "Scandal in the press", text: "A political scandal costs Albion Ltd \u{00A3}60,000.", amount: 60000)
        },
        MBEventSample(row: .rulesFavour, name: "rulesFavour") {
            sample(.rulesFavour, title: "Rules in your favour", text: "A new rule helps Albion Ltd.", tone: .good)
        },
        MBEventSample(row: .competitionAuthority, name: "competitionAuthority") {
            sample(.competitionAuthority, title: "Competition authority", text: "The authority fined Albion Ltd \u{00A3}30,000.", amount: 30000)
        },
        MBEventSample(row: .antitrust, name: "antitrust") {
            sample(.antitrust, title: "Antitrust review", text: "Albion Ltd is under antitrust review.")
        },
        MBEventSample(row: .licenceReview, name: "licenceReview") {
            sample(.licenceReview, title: "Licence review", text: "The licence of Albion Ltd is under review.")
        },
        MBEventSample(row: .dirtyTrick, name: "dirtyTrick") {
            sample(.dirtyTrick, title: "Dirty trick found out", text: "A dirty trick was traced to Albion Ltd. Fine: \u{00A3}9,000.", amount: 9000)
        },
        MBEventSample(row: .tradeAssociation, name: "tradeAssociation") {
            sample(.tradeAssociation, title: "Trade association", text: "The trade association charged Albion Ltd a levy of \u{00A3}1,200.", amount: -1200)
        }
    ]
}
