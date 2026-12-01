import Foundation
import GameCore
import Simulation

@MainActor
enum MBRivalEvents {
    private struct Line {
        let id: String
        let title: String
        let body: String
        let from: String
        let companyID: Int
    }

    static func build(_ row: EventRow, _ src: MBEventSource, _ ctx: MBEventContext) -> MBEvent? {
        guard let l = line(src, ctx) else { return nil }
        switch row {
        case .rivalOpens:
            let marker = " opens next to "
            let rival = head(l.title, before: marker)
            let companyName = tail(l.title, after: marker)
            let companyID: Int = companyName.flatMap { name in ctx.engine.state.companies.first { $0.name == name }?.id } ?? l.companyID
            var e = MBEventKit.base(row, id: l.id, ctx)
            e.title = ctx.engine.displayText(l.title, companyID: companyID)
            e.text = ctx.engine.displayText(l.body, companyID: companyID)
            e.companyID = companyID
            e.lead = .crestPair(rival.flatMap { MBEventKit.rivalCrest($0) }, MBEventKit.companyCrest(ctx, companyID))
            e.link = .companyAt(companyID, .customers)
            return e
        case .rivalPriceCut:
            var e = MBEventKit.base(row, id: l.id, ctx)
            e.title = ctx.engine.displayText(l.title, companyID: l.companyID)
            e.text = ctx.engine.displayText(l.body, companyID: l.companyID)
            e.companyID = l.companyID
            let rival = head(l.title, before: " cut prices ")
            e.lead = .crest(rival.flatMap { MBEventKit.rivalCrest($0) }, greyed: false)
            if let percent = l.title.split(separator: " ").last(where: { $0.hasSuffix("%") }) {
                e.pill = MBEventPill(text: "\u{2212}" + String(percent), up: false)
            }
            return e
        case .rivalBust:
            var e = MBEventKit.base(row, id: l.id, ctx)
            e.title = ctx.engine.displayText(l.title, companyID: l.companyID)
            e.text = ctx.engine.displayText(l.body, companyID: l.companyID)
            e.companyID = l.companyID
            e.tone = .good
            let rival = head(l.title, before: " has ")
            e.lead = .crest(rival.flatMap { MBEventKit.rivalCrest($0) }, greyed: true)
            return e
        case .rivalGroupMove:
            var e = MBEventKit.base(row, id: l.id, ctx)
            e.title = ctx.engine.displayText(l.title, companyID: l.companyID)
            e.text = ctx.engine.displayText(l.body, companyID: l.companyID)
            e.companyID = l.companyID
            let group = tail(l.from, after: ", ") ?? l.from
            e.lead = .crest(MBEventKit.rivalCrest(group), greyed: false)
            return e
        case .marketEvent:
            var e = MBEventKit.base(row, id: l.id, ctx)
            e.title = ""
            e.text = ctx.engine.displayText(l.title, companyID: l.companyID)
            e.tone = .info
            return e
        default:
            return nil
        }
    }

    static let samples: [MBEventSample] = [
        MBEventSample(row: .rivalOpens, name: EventRow.rivalOpens.rawValue) {
            var e = sample(.rivalOpens, title: "Thomas Services opens next to Albion Ltd", text: "A second Thomas Services shop is trading on your high street.")
            e.lead = .crestPair(MBEventKit.rivalCrest("Thomas Services"), MBArtKey.file("trade.cafe"))
            return e
        },
        MBEventSample(row: .rivalPriceCut, name: EventRow.rivalPriceCut.rawValue) {
            var e = sample(.rivalPriceCut, title: "Thomas Services cut prices by 10%", text: "Its coffee now undercuts yours on every menu in town.")
            e.lead = .crest(MBEventKit.rivalCrest("Thomas Services"), greyed: false)
            e.pill = MBEventPill(text: "\u{2212}10%", up: false)
            return e
        },
        MBEventSample(row: .rivalBust, name: EventRow.rivalBust.rawValue) {
            var e = sample(.rivalBust, title: "Thomas Services has gone bankrupt", text: "Its shops close this week and its customers are looking for a new cafe.", tone: .good)
            e.lead = .crest(MBEventKit.rivalCrest("Thomas Services"), greyed: true)
            return e
        },
        MBEventSample(row: .rivalGroupMove, name: EventRow.rivalGroupMove.rawValue) {
            var e = sample(.rivalGroupMove, title: "Thomas Services bought your supplier Acme", text: "Acme now answers to Thomas Services.")
            e.lead = .crest(MBEventKit.rivalCrest("Thomas Services"), greyed: false)
            return e
        },
        MBEventSample(row: .marketEvent, name: EventRow.marketEvent.rawValue) {
            sample(.marketEvent, title: "", text: "Demand for coffee is up across the city.", tone: .info)
        }
    ]

    private static func line(_ src: MBEventSource, _ ctx: MBEventContext) -> Line? {
        switch src {
        case .message(let m):
            return Line(id: "msg-\(m.id)", title: m.title, body: m.body, from: m.from, companyID: m.companyID)
        case .journal(let j) where j.kind == .message:
            return Line(id: "msg-\(j.messageID)", title: j.title, body: j.body, from: j.from, companyID: j.companyID)
        case .journal(let j):
            return Line(id: "note-" + MBEventKit.stableID(j.title) + "-\(ctx.engine.state.week)", title: j.title, body: j.body, from: j.from, companyID: j.companyID)
        default:
            return nil
        }
    }

    private static func head(_ s: String, before marker: String) -> String? {
        s.range(of: marker).map { String(s[..<$0.lowerBound]) }
    }

    private static func tail(_ s: String, after marker: String) -> String? {
        s.range(of: marker).map { String(s[$0.upperBound...]) }
    }

    private static func sample(_ row: EventRow, title: String, text: String, tone: MBEvent.Tone = .neutral) -> MBEvent {
        let spec = MBEventCatalog.spec(row)
        var e = MBEvent(id: "sample-" + row.rawValue, level: spec.level, family: spec.family, title: title, text: text)
        e.row = row
        e.feel = spec.feel
        e.sound = spec.sound
        e.painting = spec.painting.flatMap { MBEventCatalog.paintingExists($0) ? $0 : nil }
        e.layout = spec.layout
        e.seal = spec.seal
        e.lead = .glyph(spec.glyph ?? spec.family.glyph)
        e.tone = tone
        return e
    }
}
