import Foundation
import GameCore
import Events
import Simulation

@MainActor
enum MBEventRouter {
    static func event(for src: MBEventSource, _ ctx: MBEventContext) -> MBEvent? {
        var source = src
        let row: EventRow
        switch src {
        case .message(let m):
            row = EventRows.row(EventFacts(message: m), state: ctx.engine.state)
        case .journal(let j):
            if j.kind == .message, j.route != .report, let m = MBEventKit.message(j.messageID, ctx) {
                source = .message(m)
                row = EventRows.row(EventFacts(message: m), state: ctx.engine.state)
            } else {
                row = EventRows.row(EventFacts(journal: j), state: ctx.engine.state)
            }
        case .celebration(let c):
            row = EventRows.row(celebration: c)
        case .unlock(let p):
            row = p.companyID == 0 ? .featureUnlocked : .companyFeatureUnlocked
        case .payment:
            row = .bigPayment
        case .firstSale:
            row = .firstSale
        case .cash:
            row = .cashLow
        case .weather:
            row = .bigWeatherWarning
        case .answer:
            row = .decisionAnswered
        case .notice(_, _, let tone, _):
            row = tone == "bad" || tone == "warn" ? .actionRefused : .playerNotice
        case .locked:
            row = .lockedNotice
        case .luxury:
            row = .luxuryAcquired
        case .recap:
            row = .returnRecap
        }
        if row == .silent { return nil }
        let spec = MBEventCatalog.spec(row)
        if case .message(let m) = source, m.status == "open", !m.options.isEmpty, spec.level != .alarm { return nil }
        if ctx.phase == .restore, spec.level != .alarm { return nil }
        let builders: [(EventRow, MBEventSource, MBEventContext) -> MBEvent?] = [
            MBMoneyInEvents.build, MBMoneyOutEvents.build, MBPeopleJoinEvents.build, MBPeopleLeaveEvents.build,
            MBDealSignedEvents.build, MBDealLostEvents.build, MBBreakEvents.build, MBLawEvents.build,
            MBRivalEvents.build, MBWeatherEvents.build, MBEconomyEvents.build, MBBoardEvents.build,
            MBRewardEvents.build, MBDebtEvents.build, MBDecisionEvents.build
        ]
        for build in builders {
            if let e = build(row, source, ctx) { return e }
        }
        guard spec.drawn == .toast || spec.drawn == .eventCard || spec.drawn == .alarm else { return nil }
        return generic(row, spec, source, ctx)
    }

    static func events(_ entries: [JournalEntry], _ ctx: MBEventContext) -> [MBEvent] {
        var seen: Set<String> = []
        var out: [MBEvent] = []
        for entry in entries {
            guard let e = event(for: .journal(entry), ctx), seen.insert(e.id).inserted else { continue }
            out.append(e)
        }
        return out
    }

    static func answerEvents(message m: Message, label: String, answer a: DecisionAnswer, contractsBefore: Set<Int>, _ ctx: MBEventContext) -> [MBEvent] {
        var out: [MBEvent] = []
        if !label.isEmpty, let e = event(for: .answer(m, label: label, answer: a, newContractIDs: []), ctx) {
            out.append(e)
        }
        let added = Set(ctx.engine.volumeContracts(companyID: m.companyID).map(\.id)).subtracting(contractsBefore)
        for id in added.sorted() {
            if let e = MBDealSignedEvents.build(.contractSigned, .answer(m, label: label, answer: a, newContractIDs: [id]), ctx) {
                out.append(e)
            }
        }
        return out
    }

    static var samples: [MBEventSample] {
        MBMoneyInEvents.samples + MBMoneyOutEvents.samples + MBPeopleJoinEvents.samples + MBPeopleLeaveEvents.samples
            + MBDealSignedEvents.samples + MBDealLostEvents.samples + MBBreakEvents.samples + MBLawEvents.samples
            + MBRivalEvents.samples + MBWeatherEvents.samples + MBEconomyEvents.samples + MBBoardEvents.samples
            + MBRewardEvents.samples + MBDebtEvents.samples + MBDecisionEvents.samples
    }

    private static func generic(_ row: EventRow, _ spec: MBEventSpec, _ src: MBEventSource, _ ctx: MBEventContext) -> MBEvent {
        var title = ""
        var text = ""
        var companyID = 0
        var link: NavRoute?
        switch src {
        case .message(let m):
            title = m.title
            text = MBEventKit.firstSentence(m.body)
            companyID = m.companyID
        case .journal(let j):
            if j.kind == .note {
                text = j.title
            } else {
                title = j.title
                text = MBEventKit.firstSentence(j.body)
            }
            companyID = j.companyID
        case .notice(let t, let body, _, let l):
            title = t
            text = body
            link = l
        case .locked(let t, let body):
            title = t
            text = body
        case .luxury(let name, let price, _):
            title = name
            text = price
        case .recap(let t, let lines):
            title = t
            text = lines.joined(separator: " ")
        case .unlock(let p):
            title = p.title
            text = p.line
            companyID = p.companyID
        case .celebration, .payment, .firstSale, .cash, .weather, .answer:
            break
        }
        var e = MBEventKit.base(row, id: "row-\(row.rawValue)-\(MBEventKit.stableID(title + "|" + text))-\(ctx.absoluteDay)", ctx)
        e.title = title
        e.text = text
        e.companyID = companyID == 0 ? nil : companyID
        e.link = link
        if spec.drawn == .alarm {
            e.alarm = MBAlarmContent(glyph: spec.glyph ?? spec.family.glyph, cost: nil, costSuffix: nil, paragraph: text, ring: nil, portraits: [], tally: nil, seal: nil, picture: nil)
            e.choices = [MBEventChoice(title: "Understood", amount: nil, id: 0, style: .primary, action: .dismiss)]
        }
        return e
    }
}
