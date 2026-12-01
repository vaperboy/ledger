import Foundation
import GameCore
import Simulation

@MainActor
enum MBMoneyOutEvents {
    private struct Facts {
        var id: String
        var title: String
        var body: String
        var from: String
        var tone: String
        var companyID: Int
    }

    private static func facts(_ src: MBEventSource, _ ctx: MBEventContext) -> Facts? {
        switch src {
        case .message(let m):
            return Facts(id: "msg-\(m.id)", title: m.title, body: m.body, from: m.from, tone: m.tone, companyID: m.companyID)
        case .journal(let j):
            let id = j.kind == .message ? "msg-\(j.messageID)" : "note-" + MBEventKit.stableID(j.body) + "-\(ctx.engine.state.week)"
            return Facts(id: id, title: j.title, body: j.body, from: j.from, tone: j.tone, companyID: j.companyID)
        default:
            return nil
        }
    }

    private static func tone(_ s: String) -> MBEvent.Tone {
        s == "bad" ? .bad : s == "good" ? .good : .neutral
    }

    private static func spend(_ e: inout MBEvent, _ f: Facts, _ ctx: MBEventContext, forceNegative: Bool) {
        let currency = MBEventKit.currency(ctx, companyID: f.companyID)
        e.title = ctx.engine.displayText(f.title, companyID: f.companyID)
        e.text = MBEventKit.firstSentence(ctx.engine.displayText(f.body, companyID: f.companyID))
        e.companyID = f.companyID
        e.tone = tone(f.tone)
        e.link = .company(f.companyID)
        if let found = MBEventKit.amount(in: f.body, currency: currency) {
            let value = forceNegative ? -abs(found) : found
            e.amount = value
            e.currencyCode = MBEventKit.code(currency)
            MBEventKit.withSize(&e, change: value, netWorth: ctx.netWorthBefore)
        }
    }

    static func build(_ row: EventRow, _ src: MBEventSource, _ ctx: MBEventContext) -> MBEvent? {
        switch row {
        case .badAutoEvent:
            guard let f = facts(src, ctx) else { return nil }
            var e = MBEventKit.base(row, id: f.id, ctx)
            spend(&e, f, ctx, forceNegative: true)
            e.lead = .glyph(.coinOut)
            if e.size == .xl {
                e.level = .card
                e.goldEdge = false
                e.isLarge = true
                e.feel = .moneyOut(.xl)
                e.sound = .coinOut(.xl)
            }
            return e
        case .deliveryTrouble:
            guard let f = facts(src, ctx) else { return nil }
            var e = MBEventKit.base(row, id: f.id, ctx)
            spend(&e, f, ctx, forceNegative: true)
            if e.amount == nil {
                e.feel = .moneyOut(.s)
                e.sound = .coinOut(.s)
            }
            return e
        case .supplierChange:
            guard let f = facts(src, ctx) else { return nil }
            var e = MBEventKit.base(row, id: f.id, ctx)
            e.title = ctx.engine.displayText(f.title, companyID: f.companyID)
            e.text = MBEventKit.firstSentence(ctx.engine.displayText(f.body, companyID: f.companyID))
            e.companyID = f.companyID
            e.tone = tone(f.tone)
            e.link = .company(f.companyID)
            e.crest = MBEventKit.rivalCrest(f.from)
            return e
        case .contractPenalty:
            guard let f = facts(src, ctx) else { return nil }
            var e = MBEventKit.base(row, id: f.id, ctx)
            spend(&e, f, ctx, forceNegative: true)
            e.text = ctx.engine.displayText(f.body, companyID: f.companyID)
            e.crest = MBEventKit.rivalCrest(f.from)
            return e
        case .cashLow:
            guard case .cash(let stage) = src, stage != .ok else { return nil }
            var e = MBEventKit.base(row, id: "cash-\(stage.rawValue)-\(ctx.absoluteDay)", ctx)
            e.tone = .warn
            e.text = stage == .critical ? "Your account is below zero." : "Cash is low. A bill waits until tomorrow."
            e.action = .bank(.statements)
            e.feel = .cashLow
            e.sound = .cashLow
            e.cueTwice = stage == .critical
            return e
        default:
            return nil
        }
    }

    private static let netWorth: Double = 500_000

    private static func toast(_ row: EventRow, _ name: String, title: String, text: String, amount: Double?, crest: MBArtKey? = nil, glyph: MBIcon? = nil) -> MBEventSample {
        MBEventSample(row: row, name: name) {
            let spec = MBEventCatalog.spec(row)
            var e = MBEvent(id: "sample-" + name, level: spec.level, family: spec.family, title: title, text: text)
            e.row = row
            e.feel = spec.feel
            e.sound = spec.sound
            e.tone = .bad
            e.crest = crest
            e.lead = .glyph(glyph ?? spec.glyph ?? spec.family.glyph)
            if let amount {
                e.amount = amount
                e.currencyCode = "GBP"
                MBEventKit.withSize(&e, change: amount, netWorth: netWorth)
            }
            return e
        }
    }

    private static func cash(_ stage: MBCashStage, _ name: String, text: String) -> MBEventSample {
        MBEventSample(row: .cashLow, name: name) {
            var e = MBEvent(id: "sample-" + name, level: .toast, family: .debt, title: "", text: text)
            e.row = .cashLow
            e.tone = .warn
            e.action = .bank(.statements)
            e.feel = .cashLow
            e.sound = .cashLow
            e.cueTwice = stage == .critical
            e.lead = .glyph(.coinOut)
            return e
        }
    }

    private static func silent(_ row: EventRow, _ name: String, title: String, text: String) -> MBEventSample {
        MBEventSample(row: row, name: name) {
            let spec = MBEventCatalog.spec(row)
            var e = MBEvent(id: "sample-" + name, level: spec.level, family: spec.family, title: title, text: text)
            e.row = row
            return e
        }
    }

    static let samples: [MBEventSample] = [
        toast(.badAutoEvent, "badAutoEvent", title: "Fuel prices jumped", text: "Running costs went up this week.", amount: -2_800, glyph: .coinOut),
        toast(.deliveryTrouble, "deliveryTrouble", title: "Delivery held at the border", text: "Stock will arrive late.", amount: nil),
        toast(.supplierChange, "supplierChange", title: "Northgate Foods raised its prices", text: "Costs rise from next week.", amount: nil, crest: MBEventKit.rivalCrest("Northgate Foods")),
        toast(.contractPenalty, "contractPenalty", title: "Contract penalty", text: "A late delivery cost the company a penalty.", amount: -4_000, crest: MBEventKit.rivalCrest("Thomas Services")),
        cash(.low, "cashLow.low", text: "Cash is low. A bill waits until tomorrow."),
        cash(.critical, "cashLow.critical", text: "Your account is below zero."),
        silent(.purchasePaid, "purchasePaid", title: "Paid", text: "The purchase was paid."),
        silent(.orderFilled, "orderFilled", title: "Filled", text: "The order was filled.")
    ]
}
