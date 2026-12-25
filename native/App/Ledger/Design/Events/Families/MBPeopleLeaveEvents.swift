import Foundation
import GameCore
import Countries
import Businesses
import Events
import Simulation

@MainActor
enum MBPeopleLeaveEvents {
    private struct Entry {
        var id: String
        var title: String
        var body: String
        var companyID: Int
        var message: Message?
    }

    private static func entry(_ src: MBEventSource, _ ctx: MBEventContext) -> Entry? {
        switch src {
        case .message(let m):
            return Entry(id: "msg-\(m.id)", title: m.title, body: m.body, companyID: m.companyID, message: m)
        case .journal(let j):
            switch j.kind {
            case .message:
                return Entry(id: "msg-\(j.messageID)", title: j.title, body: j.body, companyID: j.companyID, message: MBEventKit.message(j.messageID, ctx))
            case .note:
                let text = ctx.engine.displayText(j.body, companyID: j.companyID)
                return Entry(id: "note-" + MBEventKit.stableID(text) + "-\(ctx.engine.state.week)", title: j.title, body: text, companyID: j.companyID, message: nil)
            }
        default:
            return nil
        }
    }

    private static func name(in text: String, before markers: [String]) -> String? {
        for marker in markers {
            if let r = text.range(of: marker) {
                let name = String(text[text.startIndex..<r.lowerBound]).trimmingCharacters(in: .whitespaces)
                if !name.isEmpty { return name }
            }
        }
        return nil
    }

    private static func place(in text: String, after marker: String, before end: String) -> String? {
        guard let a = text.range(of: marker), let b = text.range(of: end, range: a.upperBound..<text.endIndex) else { return nil }
        return String(text[a.upperBound..<b.lowerBound])
    }

    static func build(_ row: EventRow, _ src: MBEventSource, _ ctx: MBEventContext) -> MBEvent? {
        guard let en = entry(src, ctx) else { return nil }
        let companyID = en.companyID
        switch row {
        case .workerQuit:
            let text = ctx.engine.displayText(en.body, companyID: companyID)
            var who = text
            if let r = text.range(of: " left ") {
                who = String(text[text.startIndex..<r.lowerBound])
            }
            var e = MBEventKit.base(row, id: en.id, ctx)
            let face = MBEventKit.face(named: who, companyID: companyID, ctx)
            e.title = who + " left"
            e.text = text
            e.companyID = companyID
            e.face = face
            e.lead = .portrait(face, size: .m, leaving: true)
            if let co = ctx.engine.state.company(companyID) {
                let count = ctx.engine.state.staff(of: co).count
                let wage = ctx.engine.state.staff(of: co).reduce(0.0) { $0 + $1.monthlyWage }
                e.team = MBTeamStrip(
                    faces: MBEventKit.staffFaces(ctx, companyID: companyID, limit: 12),
                    countBefore: count + 1,
                    countAfter: count,
                    wageBefore: wage,
                    wageAfter: wage,
                    currencyCode: MBEventKit.code(MBEventKit.currency(ctx, companyID: companyID))
                )
            }
            e.link = .companyAt(companyID, .staff)
            return e
        case .managerResigns, .retirement, .partnerLeaves:
            let text = MBEventKit.firstSentence(ctx.engine.displayText(en.body, companyID: companyID))
            var e = MBEventKit.base(row, id: en.id, ctx)
            var face = en.message.flatMap { MBEventKit.face(of: $0, ctx) }
            if face == nil, let who = name(in: en.body, before: [" has resigned", " resigns", " is retiring", " sold you"]) {
                face = MBEventKit.face(named: who, companyID: companyID, ctx)
            }
            e.title = ctx.engine.displayText(en.title, companyID: companyID)
            e.text = text
            e.companyID = companyID
            e.face = face
            e.lead = .portrait(face, size: .l, leaving: true)
            if row == .partnerLeaves {
                e.action = .groupEntity(companyID: companyID, section: "boardroom")
            } else {
                e.link = .companyAt(companyID, .staff)
            }
            return e
        case .strike:
            guard let co = ctx.engine.state.company(companyID) else { return nil }
            let text = ctx.engine.displayText(en.body, companyID: companyID)
            let place = place(in: text, after: "Staff at ", before: " went on strike") ?? co.name
            var e = MBEventKit.base(row, id: en.id, ctx)
            e.title = "Strike at " + place
            e.text = text
            e.companyID = companyID
            e.crest = MBEventKit.companyCrest(ctx, companyID)
            e.alarm = MBAlarmContent(
                glyph: .personMinus,
                costLabel: "What it costs",
                cost: co.lastWeekRevenue / 7 * 0.6,
                costSuffix: " a day",
                paragraph: text,
                ring: nil,
                portraits: MBEventKit.staffFaces(ctx, companyID: companyID, limit: 12).compactMap { $0 },
                tally: nil,
                seal: nil,
                picture: nil,
                rows: strikeRows(perDay: co.lastWeekRevenue / 7 * 0.6, week: ctx.engine.state.week, currency: MBEventKit.currency(ctx, companyID: companyID))
            )
            e.choices = [
                MBEventChoice(title: "Open the team", id: 0, style: .primary, action: .route(.companyAt(companyID, .staff))),
                MBEventChoice(title: "Understood", id: 1, style: .secondary, action: .dismiss)
            ]
            e.persists = true
            return e
        default:
            return nil
        }
    }

    static let strikeWeeks = 2

    static func strikeRows(perDay: Double, week: Int, currency: Currency) -> [MBAlarmContent.Row] {
        var out: [MBAlarmContent.Row] = []
        if perDay >= 1 { out.append(MBAlarmContent.Row(label: "Two weeks cost in all", value: currency.amount(perDay * Double(strikeWeeks * 7)))) }
        out.append(MBAlarmContent.Row(label: "They are back", value: GameCalendar.dateString(week: week + strikeWeeks)))
        return out
    }

    private static let albion = MBArtKey.file("trade.cafe")
    private static let maria = MBArtKey.face("c12")

    private static func sampleBase(_ row: EventRow, _ id: String) -> MBEvent {
        let spec = MBEventCatalog.spec(row)
        var e = MBEvent(id: id, level: spec.level, family: spec.family, title: "", text: "")
        e.row = row
        e.feel = spec.feel
        e.sound = spec.sound
        e.layout = spec.layout
        e.seal = spec.seal
        e.lead = .glyph(spec.glyph ?? spec.family.glyph)
        return e
    }

    static let samples: [MBEventSample] = [
        MBEventSample(row: .workerQuit, name: "workerQuit") {
            var e = sampleBase(.workerQuit, "sample-workerQuit")
            e.title = "Maria Lopez left"
            e.text = "Maria Lopez left Albion Ltd."
            e.companyID = 1
            e.face = maria
            e.lead = .portrait(maria, size: .m, leaving: true)
            e.team = MBTeamStrip(faces: [.face("c3"), .face("c7"), .face("c9")], countBefore: 4, countAfter: 3, wageBefore: 5400, wageAfter: 5400, currencyCode: "GBP")
            return e
        },
        MBEventSample(row: .poachAttempt, name: "poachAttempt") {
            var e = sampleBase(.poachAttempt, "sample-poachAttempt")
            e.title = "Thomas Services wants to hire your manager"
            e.text = "Maria Lopez has an offer from Thomas Services."
            e.companyID = 1
            e.lead = .portraitWithCrest(maria, crest: MBEventKit.rivalCrest("Thomas Services"))
            return e
        },
        MBEventSample(row: .managerResigns, name: "managerResigns") {
            var e = sampleBase(.managerResigns, "sample-managerResigns")
            e.title = "Manager resigns"
            e.text = "Maria Lopez has resigned from Albion Ltd."
            e.companyID = 1
            e.face = maria
            e.lead = .portrait(maria, size: .l, leaving: true)
            return e
        },
        MBEventSample(row: .retirement, name: "retirement") {
            var e = sampleBase(.retirement, "sample-retirement")
            e.title = "Retirement"
            e.text = "Maria Lopez is retiring after a long career."
            e.companyID = 1
            e.face = maria
            e.lead = .portrait(maria, size: .l, leaving: true)
            return e
        },
        MBEventSample(row: .strike, name: "strike") {
            var e = sampleBase(.strike, "sample-strike")
            e.title = "Strike at Albion Ltd"
            e.text = "Staff at Albion Ltd went on strike for two weeks."
            e.companyID = 1
            e.crest = albion
            e.alarm = MBAlarmContent(
                glyph: .personMinus,
                costLabel: "What it costs",
                cost: 1240,
                costSuffix: " a day",
                paragraph: e.text,
                ring: nil,
                portraits: (1...8).map { MBArtKey.face("c\($0)") },
                tally: nil,
                seal: nil,
                picture: nil
            )
            e.choices = [
                MBEventChoice(title: "Open the team", id: 0, style: .secondary, action: .dismiss),
                MBEventChoice(title: "Understood", id: 1, style: .primary, action: .dismiss)
            ]
            e.persists = true
            return e
        },
        MBEventSample(row: .partnerLeaves, name: "partnerLeaves") {
            var e = sampleBase(.partnerLeaves, "sample-partnerLeaves")
            e.title = "Partner leaves"
            e.text = "Maria Lopez sold you her share of Albion Ltd."
            e.companyID = 1
            e.face = maria
            e.lead = .portrait(maria, size: .l, leaving: true)
            return e
        }
    ]
}
