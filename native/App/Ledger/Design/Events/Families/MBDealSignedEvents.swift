import Foundation
import GameCore
import Businesses
import Simulation

private struct DealParts {
    var id: String
    var messageID: Int
    var from: String
    var title: String
    var body: String
    var companyID: Int
}

private func dealParts(_ src: MBEventSource, _ ctx: MBEventContext) -> DealParts? {
    switch src {
    case .message(let m):
        return DealParts(id: "msg-\(m.id)", messageID: m.id, from: m.from, title: m.title, body: m.body, companyID: m.companyID)
    case .journal(let j):
        let text: String = j.body.isEmpty ? j.title : j.body
        let id = j.kind == .message ? "msg-\(j.messageID)" : "note-" + MBEventKit.stableID(text) + "-\(ctx.engine.state.week)"
        return DealParts(id: id, messageID: j.messageID, from: j.from, title: j.title, body: text, companyID: j.companyID)
    default:
        return nil
    }
}

private func dealMatch(_ pattern: String, in text: String) -> [String]? {
    guard let regex = try? NSRegularExpression(pattern: pattern),
          let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else { return nil }
    return (1..<match.numberOfRanges).compactMap { Range(match.range(at: $0), in: text).map { String(text[$0]) } }
}

private func dealMoment(tag: String, headline: String, leftName: String, rightName: String?, rightRole: String?) -> MBMomentContent {
    MBMomentContent(tag: tag, headline: headline, leftName: leftName, leftRole: "Your company", rightName: rightName, rightRole: rightRole)
}

@MainActor
enum MBDealSignedEvents {
    static func build(_ row: EventRow, _ src: MBEventSource, _ ctx: MBEventContext) -> MBEvent? {
        switch row {
        case .bigMeetingOffer:
            guard let p = dealParts(src, ctx) else { return nil }
            var e = MBEventKit.base(row, id: p.id, ctx)
            e.title = p.title
            e.text = "An offer is on the table for 3 weeks."
            e.goldEdge = true
            let group = p.title.hasPrefix("Big meeting: ") ? String(p.title.dropFirst("Big meeting: ".count)) : p.title
            e.lead = .crest(MBEventKit.rivalCrest(group), greyed: false)
            e.action = .message(p.messageID)
            e.companyID = p.companyID
            return e
        case .contractSigned:
            guard case .answer(let m, _, _, let ids) = src, let id = ids.first,
                  let d = ctx.engine.contractDetail(companyID: m.companyID, contractID: id) else { return nil }
            return contractSigned(row, m, d, id, ctx)
        case .contractRenewed:
            guard let p = dealParts(src, ctx) else { return nil }
            var e = MBEventKit.base(row, id: p.id, ctx)
            e.title = p.title
            e.text = ctx.engine.displayText(p.body, companyID: p.companyID)
            e.lead = .crest(MBEventKit.rivalCrest(p.from), greyed: false)
            e.seal = "Renewed"
            e.companyID = p.companyID
            return e
        case .tenderWon:
            return tenderWon(row, src, ctx)
        case .listed:
            return listed(row, src, ctx)
        case .companySold:
            return companySold(row, src, ctx)
        case .stakeBought:
            return stakeBought(row, src, ctx)
        case .startupFounded:
            return startupFounded(row, src, ctx)
        default:
            return nil
        }
    }

    private static func contractSigned(_ row: EventRow, _ m: Message, _ d: VolumeContracts.Detail, _ id: Int, _ ctx: MBEventContext) -> MBEvent {
        let currency = MBEventKit.currency(ctx, companyID: m.companyID)
        let code = MBEventKit.code(currency)
        let company = ctx.engine.state.company(m.companyID)?.name ?? ""
        let crest = MBEventKit.companyCrest(ctx, m.companyID)
        let c = d.contract
        let weeks = c.endWeek - c.startWeek
        let months = max(1, weeks / 4)
        let figure = currency.amount(d.worthAYear)
        var e = MBEventKit.base(row, id: "contract-\(m.companyID)-\(id)", ctx)
        e.title = "Contract signed"
        e.text = "\(company) signed a \(months)-month \(c.name) contract with \(c.customer) worth \(figure) a year."
        e.companyID = m.companyID
        e.crest = crest
        e.lead = .crestPair(crest, MBEventKit.rivalCrest(c.customer))
        e.amount = d.worthAYear
        e.currencyCode = code
        var mo = dealMoment(tag: MBEventKit.tag("New contract", ctx), headline: "Contract signed", leftName: company, rightName: c.customer, rightRole: "Client")
        mo.figureLabel = "Contract value"
        mo.figure = .money(d.worthAYear, currencyCode: code)
        mo.perLine = "a year · " + c.name.lowercased()
        mo.wellLeft = "\(months)-month term"
        mo.wellRight = GameCalendar.monthString(week: c.startWeek) + " – " + GameCalendar.monthString(week: c.endWeek)
        mo.term = MBMomentContent.Term(done: 0, total: months, start: GameCalendar.monthString(week: c.startWeek), end: GameCalendar.monthString(week: c.endWeek))
        mo.copy = e.text
        mo.bold = [company, c.customer, figure + " a year"]
        mo.landFeel = .sealThud
        mo.landSounds = [.signature, .stamp]
        e.moment = mo
        let key = "ledger.firstContract." + GameStore.saveID(ctx.engine.state)
        let first = !UserDefaults.standard.bool(forKey: key)
        if first { UserDefaults.standard.set(true, forKey: key) }
        let extraLarge = d.worthAYear >= 0.05 * ctx.netWorthBefore
        if !(first || extraLarge) { e.painting = nil }
        return e
    }

    private static func tenderWon(_ row: EventRow, _ src: MBEventSource, _ ctx: MBEventContext) -> MBEvent? {
        guard let p = dealParts(src, ctx) else { return nil }
        let currency = MBEventKit.currency(ctx, companyID: p.companyID)
        let code = MBEventKit.code(currency)
        let company = ctx.engine.state.company(p.companyID)?.name ?? ""
        let crest = MBEventKit.companyCrest(ctx, p.companyID)
        let text = ctx.engine.displayText(p.body, companyID: p.companyID)
        var e = MBEventKit.base(row, id: p.id, ctx)
        e.title = "Tender won"
        e.text = text
        e.companyID = p.companyID
        e.crest = crest
        e.lead = .crestPair(crest, MBEventKit.rivalCrest(p.from))
        var mo = dealMoment(tag: MBEventKit.tag("Tender won", ctx), headline: "Tender won", leftName: company, rightName: p.from, rightRole: "Awarding body")
        mo.figureLabel = "Award value"
        if let amount = MBEventKit.amount(in: text, currency: currency) {
            mo.figure = .money(amount, currencyCode: code)
            e.amount = amount
            e.currencyCode = code
        } else if let n = dealMatch("with ([0-9]+) points", in: text)?.first.flatMap({ Int($0) }) {
            mo.figure = .count(n, unit: "points")
        }
        mo.wellLeft = "Awarded"
        mo.wellRight = GameCalendar.dateString(week: ctx.engine.state.week)
        mo.copy = text
        e.moment = mo
        return e
    }

    private static func listed(_ row: EventRow, _ src: MBEventSource, _ ctx: MBEventContext) -> MBEvent? {
        guard let p = dealParts(src, ctx) else { return nil }
        let currency = MBEventKit.currency(ctx, companyID: p.companyID)
        let code = MBEventKit.code(currency)
        let company = ctx.engine.state.company(p.companyID)?.name ?? ""
        let crest = MBEventKit.companyCrest(ctx, p.companyID)
        let text = ctx.engine.displayText(p.body, companyID: p.companyID)
        var e = MBEventKit.base(row, id: p.id, ctx)
        e.title = "Listed on the exchange"
        e.text = text
        e.companyID = p.companyID
        e.crest = crest
        var mo = dealMoment(tag: MBEventKit.tag("Listed", ctx), headline: "Listed on the exchange", leftName: company, rightName: nil, rightRole: nil)
        mo.rightIcon = .exchange
        mo.figureLabel = "Value at listing"
        let shares = dealMatch("Its ([0-9,]+) shares", in: text)?.first.flatMap { Double($0.replacingOccurrences(of: ",", with: "")) }
        let price = text.range(of: "about ").flatMap { MBEventKit.amount(in: String(text[$0.upperBound...]), currency: currency) }
        if let shares, let price {
            mo.figure = .money(shares * price, currencyCode: code)
            e.amount = shares * price
            e.currencyCode = code
        }
        mo.wellLeft = "You keep"
        mo.wellRight = (dealMatch("You keep ([0-9]+)[\u{00A0} ]?%", in: text)?.first).map { $0 + "%" } ?? ""
        mo.copy = text
        mo.landFeel = .bell
        mo.landSounds = [.closingBell]
        e.moment = mo
        return e
    }

    private static func companySold(_ row: EventRow, _ src: MBEventSource, _ ctx: MBEventContext) -> MBEvent? {
        guard let p = dealParts(src, ctx),
              let parts = dealMatch("Sold (.+) for (.+) to (.+)\\.", in: p.body), parts.count == 3,
              let co = ctx.engine.state.companies.first(where: { $0.name == parts[0] && $0.status == .sold }) else { return nil }
        let currency = ctx.engine.homeCurrency
        let code = MBEventKit.code(currency)
        let proceeds = MBEventKit.amount(in: parts[1], currency: currency)
        let crest = MBEventKit.companyCrest(ctx, co.id)
        let text = ctx.engine.displayText(p.body, companyID: co.id)
        var e = MBEventKit.base(row, id: "sold-\(co.id)-\(ctx.engine.state.week)", ctx)
        e.title = "Company sold"
        e.text = text
        e.companyID = co.id
        e.crest = crest
        e.lead = .crestPair(crest, MBEventKit.rivalCrest(parts[2]))
        var mo = dealMoment(tag: MBEventKit.tag("Sold", ctx), headline: "Company sold", leftName: parts[0], rightName: parts[2], rightRole: "Buyer")
        mo.figureLabel = "Sale price"
        if let proceeds {
            mo.figure = .money(proceeds, currencyCode: code)
            mo.wellRight = currency.amount(proceeds)
            e.amount = proceeds
            e.currencyCode = code
        }
        mo.wellLeft = "Yours after debt and tax"
        mo.copy = text
        e.moment = mo
        return e
    }

    private static func stakeBought(_ row: EventRow, _ src: MBEventSource, _ ctx: MBEventContext) -> MBEvent? {
        guard let p = dealParts(src, ctx) else { return nil }
        let text = ctx.engine.displayText(p.body, companyID: p.companyID)
        var target = "a rival"
        if text.hasPrefix("You bought ") {
            let rest = String(text.dropFirst("You bought ".count))
            if let r = rest.range(of: " in ") ?? rest.range(of: ".") {
                let name = String(rest[rest.startIndex..<r.lowerBound])
                if !name.isEmpty { target = name }
            }
        }
        let company = ctx.engine.state.company(p.companyID)?.name ?? ""
        var e = MBEventKit.base(row, id: p.id, ctx)
        e.title = "Stake bought"
        e.text = text
        e.companyID = p.companyID
        var mo = dealMoment(tag: MBEventKit.tag("Acquired", ctx), headline: "Stake bought", leftName: company, rightName: target, rightRole: nil)
        if let pct = dealMatch("([0-9]+)[\u{00A0} ]?%", in: text)?.first.flatMap({ Int($0) }) {
            mo.figure = .count(pct, unit: "%")
        }
        mo.copy = text
        e.moment = mo
        return e
    }

    private static func startupFounded(_ row: EventRow, _ src: MBEventSource, _ ctx: MBEventContext) -> MBEvent? {
        guard let p = dealParts(src, ctx) else { return nil }
        let text = ctx.engine.displayText(p.body, companyID: p.companyID)
        let founded = text.hasSuffix(" is founded as a company of yours.")
        let suffix = founded ? " is founded as a company of yours." : " is launched."
        guard text.hasSuffix(suffix) else { return nil }
        let name = String(text.dropLast(suffix.count))
        var e = MBEventKit.base(row, id: p.id, ctx)
        e.layout = .rank
        e.seal = founded ? "Founded" : "Launched"
        e.title = founded ? "Startup founded" : "Startup launched"
        e.text = text
        e.companyID = p.companyID
        var mo = dealMoment(tag: MBEventKit.tag(e.seal ?? "", ctx), headline: e.title, leftName: name, rightName: nil, rightRole: nil)
        mo.centerText = name.first.map { String($0) }
        mo.copy = text
        e.moment = mo
        return e
    }

    static let samples: [MBEventSample] = [
        MBEventSample(row: .contractSigned, name: "contractSigned") {
            var e = sample(.contractSigned, "Contract signed", "Hughes Ltd signed a 12-month Office fit-out contract with Thomas Services worth £48,000 a year.")
            e.crest = .file("trade.cafe")
            e.lead = .crestPair(.file("trade.cafe"), MBEventKit.rivalCrest("Thomas Services"))
            var mo = MBMomentContent(tag: "New contract · 1 Feb 2027", headline: "Contract signed", leftName: "Hughes Ltd", leftRole: "Your company", rightName: "Thomas Services", rightRole: "Client")
            mo.figureLabel = "Contract value"
            mo.figure = .money(48000, currencyCode: "GBP")
            mo.perLine = "a year · office fit-out"
            mo.wellLeft = "12-month term"
            mo.wellRight = "Feb 2027 – Jan 2028"
            mo.term = MBMomentContent.Term(done: 0, total: 12)
            mo.copy = e.text
            mo.bold = ["Hughes Ltd", "Thomas Services", "£48,000 a year"]
            mo.landFeel = .sealThud
            mo.landSounds = [.signature, .stamp]
            e.moment = mo
            return e
        },
        MBEventSample(row: .tenderWon, name: "tenderWon") {
            var e = sample(.tenderWon, "Tender won", "Thomas Services awarded Albion Ltd the supply tender with 84 points.")
            e.crest = .file("trade.cafe")
            e.lead = .crestPair(.file("trade.cafe"), MBEventKit.rivalCrest("Thomas Services"))
            var mo = MBMomentContent(tag: "Tender won · 1 Feb 2027", headline: "Tender won", leftName: "Albion Ltd", leftRole: "Your company", rightName: "Thomas Services", rightRole: "Awarding body")
            mo.figureLabel = "Award value"
            mo.figure = .count(84, unit: "points")
            mo.wellLeft = "Awarded"
            mo.wellRight = "1 Feb 2027"
            mo.copy = e.text
            e.moment = mo
            return e
        },
        MBEventSample(row: .listed, name: "listed") {
            var e = sample(.listed, "Listed on the exchange", "Albion Ltd is listed. Its 1,000,000 shares open at about £2.50. You keep 60%.")
            e.crest = .file("trade.cafe")
            var mo = MBMomentContent(tag: "Listed · 1 Feb 2027", headline: "Listed on the exchange", leftName: "Albion Ltd", leftRole: "Your company")
            mo.rightIcon = .exchange
            mo.figureLabel = "Value at listing"
            mo.figure = .money(2_500_000, currencyCode: "GBP")
            mo.wellLeft = "You keep"
            mo.wellRight = "60%"
            mo.copy = e.text
            mo.landFeel = .bell
            mo.landSounds = [.closingBell]
            e.moment = mo
            return e
        },
        MBEventSample(row: .companySold, name: "companySold") {
            var e = sample(.companySold, "Company sold", "Sold Albion Ltd for £2,400,000 to Thomas Services.")
            e.crest = .file("trade.cafe")
            e.lead = .crestPair(.file("trade.cafe"), MBEventKit.rivalCrest("Thomas Services"))
            var mo = MBMomentContent(tag: "Sold · 1 Feb 2027", headline: "Company sold", leftName: "Albion Ltd", leftRole: "Your company", rightName: "Thomas Services", rightRole: "Buyer")
            mo.figureLabel = "Sale price"
            mo.figure = .money(2_400_000, currencyCode: "GBP")
            mo.wellLeft = "Yours after debt and tax"
            mo.wellRight = "£2,400,000"
            mo.copy = e.text
            e.moment = mo
            return e
        },
        MBEventSample(row: .stakeBought, name: "stakeBought") {
            var e = sample(.stakeBought, "Stake bought", "You bought Thomas Services in a 40% deal.")
            e.crest = .file("trade.cafe")
            var mo = MBMomentContent(tag: "Acquired · 1 Feb 2027", headline: "Stake bought", leftName: "Albion Ltd", leftRole: "Your company", rightName: "Thomas Services")
            mo.figureLabel = "Contract value"
            mo.figure = .count(40, unit: "%")
            mo.copy = e.text
            e.moment = mo
            return e
        },
        MBEventSample(row: .startupFounded, name: "startupFounded") {
            var e = sample(.startupFounded, "Startup founded", "Albion Ltd is founded as a company of yours.")
            e.layout = .rank
            e.seal = "Founded"
            var mo = MBMomentContent(tag: "Founded · 1 Feb 2027", headline: "Startup founded", leftName: "Albion Ltd", leftRole: "Your company")
            mo.centerText = "A"
            mo.copy = e.text
            e.moment = mo
            return e
        },
        MBEventSample(row: .contractRenewed, name: "contractRenewed") {
            var e = sample(.contractRenewed, "Contract renewed", "Thomas Services renewed the Office fit-out contract for another year.")
            e.crest = .file("trade.cafe")
            e.lead = .crest(MBEventKit.rivalCrest("Thomas Services"), greyed: false)
            e.seal = "Renewed"
            return e
        },
        MBEventSample(row: .bigMeetingOffer, name: "bigMeetingOffer") {
            var e = sample(.bigMeetingOffer, "Big meeting: Thomas Services", "An offer is on the table for 3 weeks.")
            e.goldEdge = true
            e.lead = .crest(MBEventKit.rivalCrest("Thomas Services"), greyed: false)
            return e
        },
        MBEventSample(row: .offerReceived, name: "offerReceived") {
            var e = sample(.offerReceived, "Offer received", "Thomas Services offers £2,400,000 for Albion Ltd.")
            e.lead = .crest(MBEventKit.rivalCrest("Thomas Services"), greyed: false)
            return e
        },
        MBEventSample(row: .contractOffer, name: "contractOffer") {
            var e = sample(.contractOffer, "Contract offer", "Thomas Services offers a 12-month contract worth £48,000 a year.")
            e.lead = .crest(MBEventKit.rivalCrest("Thomas Services"), greyed: false)
            return e
        },
        MBEventSample(row: .firstCompanyFounded, name: "firstCompanyFounded") {
            var e = sample(.firstCompanyFounded, "Company founded", "Albion Ltd is founded.")
            e.crest = .file("trade.cafe")
            return e
        },
        MBEventSample(row: .laterCompanyFounded, name: "laterCompanyFounded") {
            var e = sample(.laterCompanyFounded, "Company founded", "Hughes Ltd is founded.")
            e.crest = .file("trade.cafe")
            return e
        },
        MBEventSample(row: .loanApproved, name: "loanApproved") {
            var e = sample(.loanApproved, "Loan approved", "Your bank approved a loan of £250,000.")
            e.amount = 250_000
            e.currencyCode = "GBP"
            return e
        }
    ]

    private static func sample(_ row: EventRow, _ title: String, _ text: String) -> MBEvent {
        let spec = MBEventCatalog.spec(row)
        var e = MBEvent(id: "sample-" + row.rawValue, level: spec.level, family: spec.family, title: title, text: text)
        e.row = row
        e.feel = spec.feel
        e.sound = spec.sound
        e.painting = spec.painting.flatMap { MBEventCatalog.paintingExists($0) ? $0 : nil }
        e.layout = spec.layout
        e.seal = spec.seal
        e.lead = .glyph(spec.glyph ?? spec.family.glyph)
        return e
    }
}
