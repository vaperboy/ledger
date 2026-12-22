import Foundation
import GameCore
import Countries
import Businesses
import Events
import Simulation

enum MBEventSource {
    case message(Message)
    case journal(JournalEntry)
    case celebration(Celebration)
    case unlock(UnlockPrompt)
    case payment(amount: Double, from: String, companyID: Int)
    case firstSale(amount: Double, from: String)
    case cash(MBCashStage)
    case weather(WeatherEvents.BigWarning)
    case answer(Message, label: String, answer: DecisionAnswer, newContractIDs: [Int])
    case notice(title: String, text: String, tone: String, link: NavRoute?)
    case locked(title: String, text: String)
    case luxury(name: String, price: String, itemID: String?)
    case recap(title: String, lines: [String])
}

enum MBEventPhase {
    case day, action, restore
}

struct MBEventContext {
    let engine: GameEngine
    let phase: MBEventPhase
    let netWorthBefore: Double

    var absoluteDay: Int { engine.state.week * 7 + engine.state.day }
}

struct MBEventSample {
    let row: EventRow
    let name: String
    let make: @MainActor () -> MBEvent
}

@MainActor
enum MBEventKit {
    static func base(_ row: EventRow, id: String, _ ctx: MBEventContext) -> MBEvent {
        let spec = MBEventCatalog.spec(row)
        var e = MBEvent(id: id, level: spec.level, family: spec.family, title: "", text: "")
        e.row = row
        e.feel = spec.feel
        e.sound = spec.sound
        e.painting = spec.painting.flatMap { MBEventCatalog.paintingExists($0) ? $0 : nil }
        e.layout = spec.layout
        e.seal = spec.seal
        e.lead = .glyph(spec.glyph ?? spec.family.glyph)
        e.arrivedDay = ctx.absoluteDay
        return e
    }

    static func withSize(_ e: inout MBEvent, change: Double, netWorth: Double) {
        let size = MBMoneySize.of(change: change, netWorthBefore: netWorth)
        e.size = size
        guard let row = e.row, MBEventCatalog.spec(row).sizedMoney else { return }
        if let size {
            e.feel = change >= 0 ? .moneyIn(size) : .moneyOut(size)
            e.sound = change >= 0 ? .coinIn(size) : .coinOut(size)
        } else {
            e.feel = nil
            e.sound = nil
        }
    }

    static func amount(in text: String, currency: Currency) -> Double? {
        let sy = currency.country.currencySymbol
        let behind = currency.symbolTrails
        let digits = "([0-9][0-9,\u{00A0}.]*)"
        let escaped = NSRegularExpression.escapedPattern(for: sy)
        let pattern = behind ? digits + "[ \u{00A0}]" + escaped : escaped + digits
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              let whole = Range(match.range, in: text),
              let group = Range(match.range(at: 1), in: text) else { return nil }
        let style = NumberStyle.home
        var number = String(text[group]).replacingOccurrences(of: style.group, with: "").replacingOccurrences(of: style.decimal, with: ".")
        while number.hasSuffix(".") { number.removeLast() }
        guard let value = Double(number) else { return nil }
        let negative = whole.lowerBound > text.startIndex && text[text.index(before: whole.lowerBound)] == "\u{2212}"
        return negative ? -value : value
    }

    static func currency(_ ctx: MBEventContext, companyID: Int) -> Currency {
        ctx.engine.state.company(companyID).map { ctx.engine.currency(for: $0) } ?? ctx.engine.homeCurrency
    }

    static func code(_ c: Currency) -> String {
        c.country.currencyCode
    }

    static func companyCrest(_ ctx: MBEventContext, _ companyID: Int) -> MBArtKey? {
        let id = ctx.engine.companyLogoID(companyID: companyID)
        return id.isEmpty ? nil : .cell(sheet: "logos", cell: id)
    }

    static func rivalCrest(_ name: String) -> MBArtKey? {
        ArtLibrary.logoKey(for: name).map { MBArtKey.cell(sheet: "logos", cell: $0) }
    }

    static func face(of m: Message, _ ctx: MBEventContext) -> MBArtKey? {
        m.inboxFace(ctx.engine).map { .face($0) }
    }

    static func face(named: String, companyID: Int, _ ctx: MBEventContext) -> MBArtKey? {
        let people = ctx.engine.state.people.values
        let match = people.first { $0.name == named && $0.employerID == companyID } ?? people.first { $0.name == named }
        return match?.faceKey.map { .face($0) }
    }

    static func staffFaces(_ ctx: MBEventContext, companyID: Int, limit: Int) -> [MBArtKey?] {
        guard let co = ctx.engine.state.company(companyID) else { return [] }
        var ids: [Int] = []
        if let m = co.managerID { ids.append(m) }
        ids.append(contentsOf: ctx.engine.state.staff(of: co).map { $0.id })
        return ids.prefix(limit).map { id in ctx.engine.state.people[id]?.faceKey.map { MBArtKey.face($0) } }
    }

    static func picture(_ ctx: MBEventContext, companyID: Int) -> MBArtKey? {
        guard let co = ctx.engine.state.company(companyID) else { return nil }
        return .cell(sheet: "premises", cell: ArtLibrary.premisesKey(kind: ctx.engine.data.catalog[co.type]?.premisesKind, squareMetres: nil, variant: co.id))
    }

    static func tag(_ word: String, _ ctx: MBEventContext) -> String {
        word + " · " + GameCalendar.dateString(week: ctx.engine.state.week, dayOffset: ctx.engine.state.day)
    }

    static func message(_ id: Int, _ ctx: MBEventContext) -> Message? {
        ctx.engine.state.messages.first { $0.id == id }
    }

    static func firstSentence(_ s: String) -> String {
        guard let r = s.range(of: ". ") else { return s }
        return String(s[s.startIndex..<r.upperBound]).trimmingCharacters(in: .whitespaces)
    }

    static func choices(of m: Message, _ ctx: MBEventContext) -> [MBEventChoice] {
        m.options.indices.map { i in
            let need = DecisionConfirm.confirmation(for: m, option: i)
            let style: MBEventChoice.Style
            if need.irreversible {
                style = .hold
            } else if i == m.options.count - 1 && m.tone == "bad" && need.amount == nil {
                style = .primary
            } else {
                style = .secondary
            }
            return MBEventChoice(
                title: ctx.engine.displayText(m.options[i]["l"].string, companyID: m.companyID),
                amount: need.irreversible ? nil : need.amount,
                id: i,
                style: style,
                action: .answer(messageID: m.id, option: i),
                refusal: ctx.engine.refusal(messageID: m.id, option: i)
            )
        }
    }

    nonisolated static func stableID(_ text: String) -> String {
        var h: UInt64 = 0xcbf29ce484222325
        for b in text.utf8 { h = (h ^ UInt64(b)) &* 0x100000001b3 }
        let hex = String(h, radix: 16)
        return String(repeating: "0", count: 16 - hex.count) + hex
    }
}
