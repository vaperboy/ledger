import Foundation
import GameCore
import Simulation

@MainActor
enum MBBreakEvents {
    static func build(_ row: EventRow, _ src: MBEventSource, _ ctx: MBEventContext) -> MBEvent? {
        guard case .message(let m) = src else { return nil }
        switch row {
        case .stockLoss:
            var e = MBEventKit.base(row, id: "msg-\(m.id)", ctx)
            let currency = MBEventKit.currency(ctx, companyID: m.companyID)
            e.title = m.title
            e.text = m.body
            e.companyID = m.companyID
            e.crest = MBEventKit.companyCrest(ctx, m.companyID)
            e.messageID = m.id
            e.currencyCode = MBEventKit.code(currency)
            if let value = MBEventKit.amount(in: m.body, currency: currency) {
                e.amount = -abs(value)
            }
            e.lead = .glyph(stockGlyph(m.title))
            return e
        case .ransomware, .fire, .dataLeak:
            var e = MBEventKit.base(row, id: "msg-\(m.id)", ctx)
            let currency = MBEventKit.currency(ctx, companyID: m.companyID)
            e.title = m.title
            e.text = m.body
            e.companyID = m.companyID
            e.crest = MBEventKit.companyCrest(ctx, m.companyID)
            e.messageID = m.id
            e.currencyCode = MBEventKit.code(currency)
            e.choices = alarmChoices(m, ctx)
            var alarm = MBAlarmContent(glyph: row == .fire ? .flame : .lockedScreen)
            alarm.paragraph = m.body
            if row == .fire {
                alarm.picture = MBEventKit.picture(ctx, companyID: m.companyID)
                if m.status == "open" && !m.options.isEmpty { alarm.costLabel = "What it can cost" }
                alarm.cost = m.options.compactMap { option -> Double? in
                    let loss = option["fx"]["loss"]
                    return loss.isNull ? nil : loss.double
                }.max()
            } else {
                alarm.cost = MBEventKit.amount(in: m.body, currency: currency)
            }
            e.alarm = alarm
            return e
        default:
            return nil
        }
    }

    private static func stockGlyph(_ title: String) -> MBIcon {
        if title == "Fire in the stock room" { return .flame }
        if title == "Water damage to stock" { return .storm }
        return .magnifier
    }

    private static func alarmChoices(_ m: Message, _ ctx: MBEventContext) -> [MBEventChoice] {
        if m.status == "open" && !m.options.isEmpty {
            return MBEventKit.choices(of: m, ctx)
        }
        return closing(m.companyID)
    }

    private static func closing(_ companyID: Int) -> [MBEventChoice] {
        [
            MBEventChoice(title: "Open the company", style: .secondary, action: .company(companyID, nil)),
            MBEventChoice(title: "Understood", style: .primary, action: .dismiss)
        ]
    }

    private static func sample(_ row: EventRow, _ name: String, title: String, text: String, amount: Double? = nil, lead: MBEventLead? = nil, alarm: MBAlarmContent? = nil, choices: [MBEventChoice] = []) -> MBEventSample {
        MBEventSample(row: row, name: name) {
            let spec = MBEventCatalog.spec(row)
            var e = MBEvent(id: "sample-" + name, level: spec.level, family: spec.family, title: title, text: text)
            e.row = row
            e.feel = spec.feel
            e.sound = spec.sound
            e.painting = spec.painting.flatMap { MBEventCatalog.paintingExists($0) ? $0 : nil }
            e.crest = .file("trade.cafe")
            e.currencyCode = "GBP"
            e.amount = amount
            e.lead = lead ?? .glyph(spec.glyph ?? spec.family.glyph)
            e.alarm = alarm
            e.choices = choices
            return e
        }
    }

    private static let premises: MBArtKey = .cell(sheet: "premises", cell: "cafe")

    static let samples: [MBEventSample] = [
        sample(.breakdown, "breakdown", title: "Van breakdown", text: "A delivery van at Albion Ltd breaks down", lead: .picture(premises)),
        sample(.premisesDamage, "premisesDamage", title: "Burst pipe", text: "Cold pipes have burst at Albion Ltd", lead: .picture(premises)),
        sample(.stockLoss, "stockLoss", title: "Fire in the stock room", text: "Albion Ltd lost stock worth £8,400.", amount: -8400, lead: .glyph(.flame)),
        sample(.ransomware, "ransomware", title: "Ransomware at Albion Ltd", text: "Ransomware has locked the systems at Albion Ltd. The attackers want £25,000.", amount: 25000, alarm: MBAlarmContent(glyph: .lockedScreen, cost: 25000, paragraph: "Ransomware has locked the systems at Albion Ltd. The attackers want £25,000."), choices: [
            MBEventChoice(title: "Pay the ransom", amount: 25000, id: 0, style: .secondary, action: .dismiss),
            MBEventChoice(title: "Restore from backups", id: 1, style: .primary, action: .dismiss)
        ]),
        sample(.fire, "fire", title: "Fire at Albion Ltd", text: "A fire has broken out at Albion Ltd.", alarm: MBAlarmContent(glyph: .flame, cost: 12000, paragraph: "A fire has broken out at Albion Ltd.", picture: premises), choices: closing(1)),
        sample(.dataLeak, "dataLeak", title: "Customer data has leaked from Albion Ltd", text: "Customer data has leaked from Albion Ltd. Fines of £6,000 may follow.", amount: 6000, alarm: MBAlarmContent(glyph: .lockedScreen, cost: 6000, paragraph: "Customer data has leaked from Albion Ltd. Fines of £6,000 may follow."), choices: closing(1))
    ]
}
