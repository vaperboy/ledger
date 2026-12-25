import Foundation
import Countries
import GameCore
import Simulation

@MainActor
enum MBMoneyInEvents {
    private struct Fields {
        var id: String
        var title: String
        var body: String
        var tone: String
        var companyID: Int
    }

    static func build(_ row: EventRow, _ src: MBEventSource, _ ctx: MBEventContext) -> MBEvent? {
        switch row {
        case .daySales:
            return nil
        case .bigPayment:
            guard case .payment(let amount, let from, let companyID) = src else { return nil }
            var e = MBEventKit.base(row, id: "pay-\(ctx.absoluteDay)", ctx)
            e.level = .card
            e.title = "Payment from " + from
            e.text = "Customers paid in today."
            e.amount = amount
            e.currencyCode = MBEventKit.code(MBEventKit.currency(ctx, companyID: companyID))
            e.companyID = companyID
            e.lead = .glyph(.coinIn)
            e.goldEdge = true
            e.isLarge = true
            e.painting = MBEventCatalog.paintingExists("moment.windfall") ? "moment.windfall" : nil
            e.link = .app(.bank)
            e.tone = .good
            e.size = MBMoneySize.of(change: amount, netWorthBefore: ctx.netWorthBefore)
            return e
        case .firstSale:
            guard case .firstSale(let amount, let from) = src else { return nil }
            return firstSale(amount: amount, from: from, currency: ctx.engine.homeCurrency, tag: MBEventKit.tag("First sale", ctx), base: MBEventKit.base(row, id: "first-sale", ctx))
        case .goodAutoEvent:
            guard let f = fields(src, ctx) else { return nil }
            var e = MBEventKit.base(row, id: f.id, ctx)
            e.level = .toast
            e.title = f.title
            e.text = MBEventKit.firstSentence(f.body)
            let currency = MBEventKit.currency(ctx, companyID: f.companyID)
            e.currencyCode = MBEventKit.code(currency)
            e.amount = MBEventKit.amount(in: f.body, currency: currency)
            e.companyID = f.companyID
            e.link = .company(f.companyID)
            e.tone = tone(f.tone)
            if let a = e.amount { MBEventKit.withSize(&e, change: a, netWorth: ctx.netWorthBefore) }
            promote(&e)
            return e
        case .dividendIn:
            guard case .journal(let j) = src else { return nil }
            let note: String = j.body.isEmpty ? j.title : j.body
            var e = MBEventKit.base(row, id: noteID(note, ctx), ctx)
            e.level = .toast
            e.title = "Dividend"
            e.text = ctx.engine.displayText(note, companyID: j.companyID)
            let currency = MBEventKit.currency(ctx, companyID: j.companyID)
            e.currencyCode = MBEventKit.code(currency)
            e.amount = MBEventKit.amount(in: note, currency: currency)
            e.companyID = j.companyID
            e.tone = .good
            if let a = e.amount { MBEventKit.withSize(&e, change: a, netWorth: ctx.netWorthBefore) }
            if j.companyID != 0 { e.action = .groupEntity(companyID: j.companyID, section: "boardroom") }
            return e
        case .quarterlyResults:
            guard case .message(let m) = src else { return nil }
            var e = MBEventKit.base(row, id: "msg-\(m.id)", ctx)
            e.level = .card
            e.title = ctx.engine.displayText(m.title, companyID: m.companyID)
            e.text = MBEventKit.firstSentence(ctx.engine.displayText(m.body, companyID: m.companyID))
            e.companyID = m.companyID
            e.messageID = m.id
            e.lead = .glyph(.exchange)
            e.pill = MBEventPill(text: m.tone == "bad" ? "Below plan" : "On plan", up: m.tone != "bad")
            e.link = .company(m.companyID)
            e.tone = tone(m.tone)
            return e
        case .fundClosed:
            guard case .message(let m) = src else { return nil }
            var e = MBEventKit.base(row, id: "msg-\(m.id)", ctx)
            e.level = .card
            e.title = "Fund closed"
            e.text = ctx.engine.displayText(m.body, companyID: m.companyID)
            e.messageID = m.id
            e.currencyCode = MBEventKit.code(ctx.engine.homeCurrency)
            e.amount = number(m.body, "got back ([0-9]+)")
            e.tone = tone(m.tone)
            e.lead = .glyph(.coinIn)
            if let a = e.amount { MBEventKit.withSize(&e, change: a, netWorth: ctx.netWorthBefore) }
            return e
        case .deferredSaleMoney:
            guard case .journal(let j) = src else { return nil }
            let note: String = j.body.isEmpty ? j.title : j.body
            var e = MBEventKit.base(row, id: noteID(note, ctx), ctx)
            e.level = .toast
            e.title = ""
            e.text = ctx.engine.displayText(note, companyID: j.companyID)
            let currency = MBEventKit.currency(ctx, companyID: j.companyID)
            e.currencyCode = MBEventKit.code(currency)
            e.amount = MBEventKit.amount(in: note, currency: currency)
            e.companyID = j.companyID
            e.tone = .good
            if let a = e.amount {
                MBEventKit.withSize(&e, change: a, netWorth: ctx.netWorthBefore)
            } else {
                e.feel = .moneyIn(.m)
                e.sound = .coinIn(.m)
            }
            return e
        case .startupExit:
            guard case .journal(let j) = src else { return nil }
            let text = ctx.engine.displayText(j.body.isEmpty ? j.title : j.body, companyID: j.companyID)
            let name = between(text, "Exit: ", " was acquired")
            let n = number(text, "pays ([0-9]+)") ?? 0
            let x = capture(text, "\\(([0-9.]+)x\\)") ?? ""
            let code = MBEventKit.code(ctx.engine.homeCurrency)
            let formatted = ctx.engine.homeCurrency.amount(n)
            var e = MBEventKit.base(row, id: noteID(j.body, ctx), ctx)
            e.level = .moment
            e.title = "Startup acquired"
            e.text = text
            e.amount = n
            e.currencyCode = code
            e.layout = .exit
            e.seal = "Exit"
            e.painting = MBEventCatalog.paintingExists("moment.exit") ? "moment.exit" : nil
            e.moment = moment(tag: MBEventKit.tag("Exit", ctx), name: name, figure: .money(n, currencyCode: code), x: x, formatted: formatted)
            return e
        default:
            return nil
        }
    }

    private static func firstSale(amount: Double, from: String, currency: Currency, tag: String, base: MBEvent) -> MBEvent {
        var e = base
        let code = MBEventKit.code(currency)
        e.title = "First sale"
        e.text = "Your first customers paid. Taken today: \(currency.amount(amount))."
        e.amount = amount
        e.currencyCode = code
        e.goldEdge = true
        var m = MBMomentContent()
        m.tag = tag
        m.headline = "First sale"
        m.leftName = from
        m.leftRole = "Customer"
        m.figureLabel = "Taken today"
        m.figure = .money(amount, currencyCode: code)
        m.wellLeft = "Paid by"
        m.wellRight = from
        m.copy = "Your first customers paid. The money is in your account. Reward: \(FirstSale.xp) XP."
        m.landFeel = .sealThud
        m.landSounds = [.till, .stamp]
        e.moment = m
        return e
    }

    static let samples: [MBEventSample] = [
        MBEventSample(row: .firstSale, name: "firstSale") {
            firstSale(amount: 240, from: "Northgate Offices", currency: MBSample.currency, tag: "First sale", base: sampleBase(.firstSale, id: "first-sale-sample"))
        },
        MBEventSample(row: .bigPayment, name: "bigPayment") {
            var e = sampleBase(.bigPayment, id: "pay-sample")
            e.level = .card
            e.title = "Payment from Northgate Offices"
            e.text = "Customers paid in today."
            e.amount = 12_400
            e.currencyCode = "GBP"
            e.lead = .glyph(.coinIn)
            e.goldEdge = true
            e.isLarge = true
            e.painting = MBEventCatalog.paintingExists("moment.windfall") ? "moment.windfall" : nil
            e.link = .app(.bank)
            e.tone = .good
            e.size = MBMoneySize.of(change: 12_400, netWorthBefore: sampleWorth)
            return e
        },
        MBEventSample(row: .goodAutoEvent, name: "goodAutoEvent") {
            var e = sampleBase(.goodAutoEvent, id: "msg-sample-good")
            e.title = "A client paid early"
            e.text = "A client paid early."
            e.amount = 3_200
            e.currencyCode = "GBP"
            e.crest = .file("trade.cafe")
            e.tone = .good
            MBEventKit.withSize(&e, change: 3_200, netWorth: sampleWorth)
            promote(&e)
            return e
        },
        MBEventSample(row: .goodAutoEvent, name: "goodAutoEvent.xl") {
            var e = sampleBase(.goodAutoEvent, id: "msg-sample-good-xl")
            e.title = "A client paid early"
            e.text = "A client paid early."
            e.amount = 2_400_000
            e.currencyCode = "GBP"
            e.crest = .file("trade.cafe")
            e.tone = .good
            MBEventKit.withSize(&e, change: 2_400_000, netWorth: sampleWorth)
            promote(&e)
            return e
        },
        MBEventSample(row: .dividendIn, name: "dividendIn") {
            var e = sampleBase(.dividendIn, id: "note-sample-dividend")
            e.title = "Dividend"
            e.text = "Thomas Services paid a dividend of £18,000."
            e.amount = 18_000
            e.currencyCode = "GBP"
            e.tone = .good
            MBEventKit.withSize(&e, change: 18_000, netWorth: sampleWorth)
            return e
        },
        MBEventSample(row: .quarterlyResults, name: "quarterlyResults") {
            var e = sampleBase(.quarterlyResults, id: "msg-sample-quarter")
            e.level = .card
            e.title = "Quarterly results"
            e.text = "Albion Ltd closed the quarter on plan."
            e.lead = .glyph(.exchange)
            e.crest = .file("trade.cafe")
            e.pill = MBEventPill(text: "On plan", up: true)
            e.tone = .good
            return e
        },
        MBEventSample(row: .fundClosed, name: "fundClosed") {
            var e = sampleBase(.fundClosed, id: "msg-sample-fund")
            e.level = .card
            e.title = "Fund closed"
            e.text = "The fund closed and you got back 1450000."
            e.amount = 1_450_000
            e.currencyCode = "GBP"
            e.tone = .good
            e.lead = .glyph(.coinIn)
            MBEventKit.withSize(&e, change: 1_450_000, netWorth: sampleWorth)
            return e
        },
        MBEventSample(row: .deferredSaleMoney, name: "deferredSaleMoney") {
            var e = sampleBase(.deferredSaleMoney, id: "note-sample-deferred")
            e.title = ""
            e.text = "The buyer's second payment of £40,000 arrived."
            e.amount = 40_000
            e.currencyCode = "GBP"
            e.tone = .good
            MBEventKit.withSize(&e, change: 40_000, netWorth: sampleWorth)
            return e
        },
        MBEventSample(row: .startupExit, name: "startupExit") {
            var e = sampleBase(.startupExit, id: "note-sample-exit")
            e.level = .moment
            e.title = "Startup acquired"
            e.text = "Exit: Maria Labs was acquired. Your stake pays 640000 (2.3x)."
            e.amount = 640_000
            e.currencyCode = "GBP"
            e.layout = .exit
            e.seal = "Exit"
            e.painting = MBEventCatalog.paintingExists("moment.exit") ? "moment.exit" : nil
            e.moment = moment(tag: "Exit", name: "Maria Labs", figure: .money(640_000, currencyCode: "GBP"), x: "2.3", formatted: "£640,000")
            return e
        },
    ]

    private static let sampleWorth: Double = 500_000

    private static func sampleBase(_ row: EventRow, id: String) -> MBEvent {
        let spec = MBEventCatalog.spec(row)
        var e = MBEvent(id: id, level: spec.level, family: spec.family, title: "", text: "")
        e.row = row
        e.feel = spec.feel
        e.sound = spec.sound
        e.painting = spec.painting.flatMap { MBEventCatalog.paintingExists($0) ? $0 : nil }
        e.layout = spec.layout
        e.seal = spec.seal
        e.lead = .glyph(spec.glyph ?? spec.family.glyph)
        return e
    }

    private static func promote(_ e: inout MBEvent) {
        guard e.size == .xl else { return }
        e.level = .card
        e.goldEdge = true
        e.isLarge = true
        e.lead = .glyph(.coinIn)
        e.feel = .bigPayment
        e.sound = .till
    }

    private static func moment(tag: String, name: String, figure: MBMomentFigure, x: String, formatted: String) -> MBMomentContent {
        MBMomentContent(
            tag: tag,
            headline: "Startup acquired",
            leftName: name,
            leftRole: "Your startup",
            rightName: "Buyer",
            rightRole: "Acquirer",
            figureLabel: "Your stake pays",
            figure: figure,
            wellLeft: "Multiple on money in",
            wellRight: x + "x",
            copy: name + " was acquired. Your stake pays " + formatted + ".",
            bold: [name, formatted],
            landFeel: .sealThud,
            landSounds: [.stamp]
        )
    }

    private static func fields(_ src: MBEventSource, _ ctx: MBEventContext) -> Fields? {
        switch src {
        case .message(let m):
            return Fields(id: "msg-\(m.id)", title: ctx.engine.displayText(m.title, companyID: m.companyID), body: ctx.engine.displayText(m.body, companyID: m.companyID), tone: m.tone, companyID: m.companyID)
        case .journal(let j):
            return Fields(id: j.kind == .message ? "msg-\(j.messageID)" : noteID(j.body, ctx), title: ctx.engine.displayText(j.title, companyID: j.companyID), body: ctx.engine.displayText(j.body, companyID: j.companyID), tone: j.tone, companyID: j.companyID)
        default:
            return nil
        }
    }

    private static func noteID(_ text: String, _ ctx: MBEventContext) -> String {
        "note-" + MBEventKit.stableID(text) + "-\(ctx.engine.state.week)"
    }

    private static func tone(_ s: String) -> MBEvent.Tone {
        switch s {
        case "good": return .good
        case "bad": return .bad
        default: return .neutral
        }
    }

    private static func capture(_ text: String, _ pattern: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              let r = Range(match.range(at: 1), in: text) else { return nil }
        return String(text[r])
    }

    private static func number(_ text: String, _ pattern: String) -> Double? {
        capture(text, pattern).flatMap { Double($0) }
    }

    private static func between(_ text: String, _ start: String, _ end: String) -> String {
        guard let a = text.range(of: start), let b = text.range(of: end, range: a.upperBound..<text.endIndex) else { return "" }
        return String(text[a.upperBound..<b.lowerBound])
    }
}
