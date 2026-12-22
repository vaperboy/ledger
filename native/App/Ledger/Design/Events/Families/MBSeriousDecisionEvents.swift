import Foundation
import GameCore
import Events
import Simulation

@MainActor
enum MBSeriousDecisionEvents {
    static func build(_ m: Message, _ ctx: MBEventContext) -> MBEvent? {
        guard m.status == "open", !m.options.isEmpty else { return nil }
        let row = EventRows.row(EventFacts(message: m), state: ctx.engine.state)
        let body = ctx.engine.displayText(m.body, companyID: m.companyID)
        var e = MBEventKit.base(row, id: "msg-\(m.id)", ctx)
        e.level = .alarm
        let spec = MBEventCatalog.spec(row)
        e.family = MBEventCatalog.family(eventID: m.eventID) ?? spec.family
        let painting = spec.painting ?? MBEventCatalog.painting(family: e.family)
        e.painting = MBEventCatalog.paintingExists(painting) ? painting : nil
        e.title = ctx.engine.displayText(m.title, companyID: m.companyID)
        e.text = body
        e.messageID = m.id
        e.tone = .bad
        e.companyID = m.companyID == 0 ? nil : m.companyID
        if m.companyID != 0 { e.crest = MBEventKit.companyCrest(ctx, m.companyID) }
        e.currencyCode = MBEventKit.code(MBEventKit.currency(ctx, companyID: m.companyID))
        var alarm = MBAlarmContent(glyph: spec.glyph ?? e.family.glyph)
        alarm.paragraph = body
        e.alarm = alarm
        e.choices = MBEventKit.choices(of: m, ctx)
        return e
    }
}
