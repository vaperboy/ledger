import Foundation
import GameCore
import Simulation

@MainActor
enum MBWeatherEvents {
    static func build(_ row: EventRow, _ src: MBEventSource, _ ctx: MBEventContext) -> MBEvent? {
        switch row {
        case .stormDamage:
            guard case .journal(let entry) = src else { return nil }
            let text = ctx.engine.displayText(entry.title, companyID: entry.companyID)
            let title = String(text.prefix { $0 != ":" }).trimmingCharacters(in: .whitespaces)
            let currency = MBEventKit.currency(ctx, companyID: entry.companyID)
            let amount = MBEventKit.amount(in: text, currency: currency)
            var e = MBEventKit.base(row, id: "note-" + MBEventKit.stableID(entry.title) + "-\(ctx.engine.state.week)", ctx)
            e.title = title
            e.text = text
            e.companyID = entry.companyID
            e.crest = MBEventKit.companyCrest(ctx, entry.companyID)
            e.amount = amount
            e.currencyCode = MBEventKit.code(currency)
            e.alarm = MBAlarmContent(glyph: .storm, cost: amount, paragraph: text)
            e.choices = [
                MBEventChoice(title: "Open the company", id: 0, style: .primary, action: .company(entry.companyID, nil)),
                MBEventChoice(title: "Understood", id: 1, style: .secondary, action: .dismiss)
            ]
            e.persists = true
            return e
        case .weatherForecast:
            guard case .message(let m) = src else { return nil }
            var e = MBEventKit.base(row, id: "msg-\(m.id)", ctx)
            e.text = ctx.engine.displayText(m.title)
            e.tone = .info
            return e
        case .bigWeatherWarning:
            guard case .weather(let w) = src else { return nil }
            var e = MBEventKit.base(row, id: "wx-\(w.countryCode)-\(w.week)-\(w.kind)", ctx)
            let names = w.companyIDs.compactMap { ctx.engine.state.company($0)?.name }
            e.title = ctx.engine.displayText(w.title)
            e.text = "Can hit: " + names.joined(separator: ", ")
            e.lead = .glyph(.storm)
            e.link = .appTab(.news)
            return e
        default:
            return nil
        }
    }

    static let samples: [MBEventSample] = [
        MBEventSample(row: .stormComing, name: "stormComing") {
            var e = MBEvent(id: "ev-stormComing", level: .card, family: .weather, title: "Storm coming", text: "Albion Ltd should prepare for a storm this week.")
            e.row = .stormComing
            e.tone = .warn
            e.companyID = 1
            e.crest = .file("trade.cafe")
            e.lead = .glyph(.storm)
            e.painting = "moment.storm"
            e.feel = .rumble
            e.sound = .thunder
            return e
        },
        MBEventSample(row: .stormDamage, name: "stormDamage") {
            var e = MBEvent(id: "ev-stormDamage", level: .alarm, family: .weather, title: "Storm damaged Albion Ltd", text: "Storm damaged Albion Ltd: about GBP 12,000 of repairs.")
            e.row = .stormDamage
            e.companyID = 1
            e.crest = .file("trade.cafe")
            e.amount = 12000
            e.currencyCode = "GBP"
            e.alarm = MBAlarmContent(glyph: .storm, cost: 12000, paragraph: e.text)
            e.choices = [
                MBEventChoice(title: "Open the company", id: 0, style: .primary, action: .company(1, nil)),
                MBEventChoice(title: "Understood", id: 1, style: .secondary, action: .dismiss)
            ]
            e.painting = "moment.storm"
            e.feel = .alarm
            e.sound = .alarm
            e.persists = true
            return e
        },
        MBEventSample(row: .weatherForecast, name: "weatherForecast") {
            var e = MBEvent(id: "ev-weatherForecast", level: .toast, family: .weather, title: "", text: "Sunny week ahead")
            e.row = .weatherForecast
            e.tone = .info
            e.sound = .toast
            return e
        },
        MBEventSample(row: .bigWeatherWarning, name: "bigWeatherWarning") {
            var e = MBEvent(id: "ev-bigWeatherWarning", level: .card, family: .weather, title: "Storm warning", text: "Can hit: Albion Ltd, Thomas Services")
            e.row = .bigWeatherWarning
            e.lead = .glyph(.storm)
            e.painting = "moment.storm"
            e.feel = .rumble
            e.sound = .thunder
            e.link = .appTab(.news)
            return e
        }
    ]
}
