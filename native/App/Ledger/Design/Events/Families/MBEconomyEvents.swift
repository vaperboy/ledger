import Foundation
import GameCore
import Simulation

@MainActor
enum MBEconomyEvents {
    static func build(_ row: EventRow, _ src: MBEventSource, _ ctx: MBEventContext) -> MBEvent? {
        guard case .message(let m) = src else { return nil }
        let question = m.status == "open" && !m.options.isEmpty
        let understood = MBEventChoice(title: "Understood", style: .primary, action: .dismiss)
        let loss = m.options.compactMap { o -> Double? in o["fx"]["loss"].isNull ? nil : o["fx"]["loss"].double }.max()
        let code = MBEventKit.code(MBEventKit.currency(ctx, companyID: m.companyID))

        switch row {
        case .countryEvent:
            var e = MBEventKit.base(row, id: "msg-\(m.id)", ctx)
            e.title = m.title
            e.text = MBEventKit.firstSentence(m.body)
            e.lead = .glyph(.globe)
            e.feel = .rumble
            e.sound = .thunder
            return e
        case .inflation:
            var e = MBEventKit.base(row, id: "msg-\(m.id)", ctx)
            e.text = m.title
            e.tone = .info
            return e
        case .macroShock:
            var e = MBEventKit.base(row, id: "msg-\(m.id)", ctx)
            e.title = m.title
            e.alarm = MBAlarmContent(glyph: .chartDown, cost: loss)
            e.currencyCode = code
            e.choices = question ? MBEventKit.choices(of: m, ctx) : [understood]
            return e
        case .marketCrashWarning:
            var e = MBEventKit.base(row, id: "msg-\(m.id)", ctx)
            e.title = m.title
            e.alarm = MBAlarmContent(glyph: .chartDown)
            e.choices = [
                MBEventChoice(title: "Open the Market", id: 0, style: .primary, action: .app(.market)),
                MBEventChoice(title: "Hold", id: 1, style: .secondary, action: .dismiss),
            ]
            return e
        case .healthScare:
            var e = MBEventKit.base(row, id: "msg-\(m.id)", ctx)
            e.title = m.title
            e.crest = MBEventKit.companyCrest(ctx, m.companyID)
            e.alarm = MBAlarmContent(glyph: .cross, cost: loss)
            e.currencyCode = code
            e.choices = question ? MBEventKit.choices(of: m, ctx) : [understood]
            return e
        default:
            return nil
        }
    }

    static let samples: [MBEventSample] = [
        MBEventSample(row: .countryEvent, name: "countryEvent") {
            var e = MBEvent(id: "sample-countryEvent", level: .card, family: .economy, title: "Growth slows across the country", text: "Output grew 0.3% last quarter, the slowest pace in three years.")
            e.row = .countryEvent
            e.lead = .glyph(.globe)
            e.feel = .rumble
            e.sound = .thunder
            return e
        },
        MBEventSample(row: .inflation, name: "inflation") {
            var e = MBEvent(id: "sample-inflation", level: .toast, family: .economy, title: "", text: "Prices are rising faster than expected")
            e.row = .inflation
            e.tone = .info
            e.sound = .toast
            return e
        },
        MBEventSample(row: .macroShock, name: "macroShock") {
            var e = MBEvent(id: "sample-macroShock", level: .alarm, family: .economy, title: "A recession is under way", text: "")
            e.row = .macroShock
            e.feel = .alarm
            e.sound = .alarm
            e.painting = "moment.economy"
            e.currencyCode = "GBP"
            e.alarm = MBAlarmContent(glyph: .chartDown, cost: 180_000)
            e.choices = [MBEventChoice(title: "Understood", style: .primary, action: .dismiss)]
            return e
        },
        MBEventSample(row: .marketCrashWarning, name: "marketCrashWarning") {
            var e = MBEvent(id: "sample-marketCrashWarning", level: .alarm, family: .economy, title: "Your broker warns of a market crash", text: "")
            e.row = .marketCrashWarning
            e.feel = .alarm
            e.sound = .alarm
            e.painting = "moment.economy"
            e.alarm = MBAlarmContent(glyph: .chartDown)
            e.choices = [
                MBEventChoice(title: "Open the Market", id: 0, style: .primary, action: .app(.market)),
                MBEventChoice(title: "Hold", id: 1, style: .secondary, action: .dismiss),
            ]
            return e
        },
        MBEventSample(row: .healthScare, name: "healthScare") {
            var e = MBEvent(id: "sample-healthScare", level: .alarm, family: .economy, title: "A health scare hits Albion Ltd", text: "")
            e.row = .healthScare
            e.feel = .alarm
            e.sound = .alarm
            e.painting = "moment.economy"
            e.crest = .file("trade.cafe")
            e.currencyCode = "GBP"
            e.alarm = MBAlarmContent(glyph: .cross, cost: 35_000)
            e.choices = [MBEventChoice(title: "Understood", style: .primary, action: .dismiss)]
            return e
        },
    ]
}
