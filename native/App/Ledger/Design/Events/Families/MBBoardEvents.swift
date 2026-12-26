import Countries
import GameCore
import Businesses
import Simulation

@MainActor
enum MBBoardEvents {
    static func build(_ row: EventRow, _ src: MBEventSource, _ ctx: MBEventContext) -> MBEvent? {
        guard case .message(let m) = src else { return nil }
        switch row {
        case .emergencyBoard:
            return emergency(m, ctx)
        case .meetingItem:
            return meeting(m, row, tone: .info, ctx)
        case .meetingResult:
            return meeting(m, row, tone: MBEvent.Tone(store: m.tone), ctx)
        case .shareholderQuestion:
            return shareholder(m, ctx)
        case .outvotedSold:
            return outvoted(m, ctx)
        default:
            return nil
        }
    }

    static let samples: [MBEventSample] = [
        MBEventSample(row: .emergencyBoard, name: "emergencyBoard", make: {
            sample("sample-emergencyBoard", .alarm, .board) { e in
                e.title = "Emergency board meeting"
                e.text = "The board meets today. Cash is gone, and the board must choose how to raise it."
                e.companyID = 1
                e.crest = .file("trade.cafe")
                e.painting = "moment.board"
                e.row = .emergencyBoard
                e.lead = .glyph(.boardTable)
                e.alarm = MBAlarmContent(glyph: .boardTable, paragraph: "The board meets today. Cash is gone, and the board must choose how to raise it.", figures: [MBAlarmContent.Figure(label: "Time left to vote", value: "6 days"), MBAlarmContent.Figure(label: "Your vote counts", value: "49%")])
                e.choices = [
                    MBEventChoice(title: "Vote now", style: .primary, action: .groupEntity(companyID: 1, section: "boardroom")),
                    MBEventChoice(title: "Later", style: .secondary, action: .dismiss),
                ]
            }
        }),
        MBEventSample(row: .meetingItem, name: "meetingItem", make: {
            sample("sample-meetingItem", .toast, .board) { e in
                e.text = "Maria Lopez put an item to the weekly meeting: a new van"
                e.tone = .info
                e.companyID = 1
                e.row = .meetingItem
                e.lead = .glyph(.boardTable)
                e.action = .groupEntity(companyID: 1, section: "boardroom")
            }
        }),
        MBEventSample(row: .meetingResult, name: "meetingResult", make: {
            sample("sample-meetingResult", .toast, .board) { e in
                e.text = "The weekly meeting decided to add a second van"
                e.tone = .good
                e.companyID = 1
                e.row = .meetingResult
                e.lead = .glyph(.boardTable)
                e.action = .groupEntity(companyID: 1, section: "boardroom")
            }
        }),
        MBEventSample(row: .shareholderQuestion, name: "shareholderQuestion", make: {
            sample("sample-shareholderQuestion", .card, .board) { e in
                e.title = "Shareholders of Albion Ltd"
                e.text = "The other owners want a vote on the dividend."
                e.companyID = 1
                e.row = .shareholderQuestion
                e.lead = .glyph(.boardTable)
                e.action = .groupEntity(companyID: 1, section: "boardroom")
            }
        }),
        MBEventSample(row: .outvotedSold, name: "outvotedSold", make: {
            sample("sample-outvotedSold", .alarm, .board) { e in
                e.title = "Albion Ltd is sold"
                e.text = "The shareholders voted to sell Albion Ltd. Your 49% stake no longer decides it."
                e.companyID = 1
                e.crest = .file("trade.cafe")
                e.seal = "Sold"
                e.painting = "moment.board"
                e.row = .outvotedSold
                e.lead = .glyph(.boardTable)
                e.alarm = MBAlarmContent(glyph: .boardTable, paragraph: "The shareholders voted to sell Albion Ltd. Your 49% stake no longer decides it.", tally: MBAlarmContent.Tally(yes: 51, no: 49), seal: "Sold", rows: soldRows)
                e.choices = [MBEventChoice(title: "Understood", style: .primary, action: .dismiss)]
            }
        }),
    ]

    private static func emergency(_ m: Message, _ ctx: MBEventContext) -> MBEvent {
        var e = MBEventKit.base(.emergencyBoard, id: "msg-\(m.id)", ctx)
        let text = ctx.engine.displayText(m.body, companyID: m.companyID)
        e.title = ctx.engine.displayText(m.title, companyID: m.companyID)
        e.text = text
        e.companyID = m.companyID
        e.crest = MBEventKit.companyCrest(ctx, m.companyID)
        var content = MBAlarmContent(glyph: .boardTable, paragraph: text)
        if let until = m.expiresWeek {
            content.figures.append(MBAlarmContent.Figure(label: "Time left to vote", value: Figures.counted(max(0, until * 7 - ctx.absoluteDay), "day", "days")))
        }
        if let own = ctx.engine.state.company(m.companyID)?.ownership {
            content.figures.append(MBAlarmContent.Figure(label: "Your vote counts", value: Figures.percentPoints(own, decimals: 0)))
        }
        if isOpenQuestion(m) {
            content.rows = m.options.isEmpty ? [] : [MBAlarmContent.Row(label: "The board can choose",
                                                                        value: m.options.map { ctx.engine.displayText($0["l"].string, companyID: m.companyID) }.joined(separator: " or "))]
            if let line = ctx.engine.noAnswerLine(messageID: m.id) { content.rows.append(MBAlarmContent.Row(label: "If you do not vote", value: line)) }
        }
        e.alarm = content
        if isOpenQuestion(m) {
            e.choices = MBEventKit.choices(of: m, ctx)
        } else {
            e.choices = [
                MBEventChoice(title: "Vote now", style: .primary, action: .groupEntity(companyID: m.companyID, section: "boardroom")),
                MBEventChoice(title: "Later", style: .secondary, action: .dismiss),
            ]
        }
        return e
    }

    private static func meeting(_ m: Message, _ row: EventRow, tone: MBEvent.Tone, _ ctx: MBEventContext) -> MBEvent {
        var e = MBEventKit.base(row, id: "msg-\(m.id)", ctx)
        e.text = ctx.engine.displayText(m.title, companyID: m.companyID)
        e.tone = tone
        e.companyID = m.companyID
        e.action = .groupEntity(companyID: m.companyID, section: "boardroom")
        return e
    }

    private static func shareholder(_ m: Message, _ ctx: MBEventContext) -> MBEvent? {
        if isOpenQuestion(m) { return nil }
        var e = MBEventKit.base(.shareholderQuestion, id: "msg-\(m.id)", ctx)
        e.title = ctx.engine.displayText(m.title, companyID: m.companyID)
        e.text = ctx.engine.displayText(m.body, companyID: m.companyID)
        e.companyID = m.companyID
        e.lead = .glyph(.boardTable)
        e.action = .groupEntity(companyID: m.companyID, section: "boardroom")
        return e
    }

    private static func outvoted(_ m: Message, _ ctx: MBEventContext) -> MBEvent {
        var e = MBEventKit.base(.outvotedSold, id: "msg-\(m.id)", ctx)
        let text = ctx.engine.displayText(m.body, companyID: m.companyID)
        let own = ctx.engine.state.company(m.companyID)?.ownership ?? 49
        e.title = ctx.engine.displayText(m.title, companyID: m.companyID)
        e.text = text
        e.companyID = m.companyID
        e.crest = MBEventKit.companyCrest(ctx, m.companyID)
        var content = MBAlarmContent(glyph: .boardTable, paragraph: text)
        content.seal = "Sold"
        let data = m.value("data")
        let share: Double = data["own"].isNull ? own : data["own"].double
        content.tally = MBAlarmContent.Tally(yes: 100 - share, no: share)
        content.sides = [Figures.percentPoints(100 - share, decimals: 0) + " voted to sell", Figures.percentPoints(share, decimals: 0) + " you, against"]
        if !data["price"].isNull {
            let currency = MBEventKit.currency(ctx, companyID: m.companyID)
            content.paragraph = data["why"].string + ". A competitor bought the company."
            content.proceeds = MBAlarmContent.Proceeds(label: "Your " + Figures.percentPoints(share, decimals: 0) + " came to", amount: data["mine"].double,
                                                       note: "The competitor paid " + currency.amount(data["price"].double) + " in all")
            content.rows = soldRows
        }
        e.alarm = content
        e.choices = [MBEventChoice(title: "Understood", style: .primary, action: .dismiss)]
        return e
    }

    static let soldRows: [MBAlarmContent.Row] = [
        MBAlarmContent.Row(label: "Your bank", value: "The money is in"),
        MBAlarmContent.Row(label: "Your group", value: "One company fewer"),
    ]

    private static func isOpenQuestion(_ m: Message) -> Bool {
        m.status == "open" && !m.options.isEmpty
    }

    private static func sample(_ id: String, _ level: MBEventLevel, _ family: MBEventFamily, _ fill: (inout MBEvent) -> Void) -> MBEvent {
        var e = MBEvent(id: id, level: level, family: family, title: "", text: "")
        fill(&e)
        return e
    }
}
