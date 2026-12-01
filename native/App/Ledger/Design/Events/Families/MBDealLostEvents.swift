import GameCore
import Simulation

@MainActor
enum MBDealLostEvents {
    private struct Origin {
        let id: String
        let party: String
        let title: String
        let text: String
        let companyID: Int
        let messageID: Int?
    }

    static func build(_ row: EventRow, _ src: MBEventSource, _ ctx: MBEventContext) -> MBEvent? {
        switch row {
        case .buyerWalked, .contractLost, .tenderLost, .supplierEnded:
            break
        default:
            return nil
        }
        guard let origin = origin(src, ctx) else { return nil }
        var e = MBEventKit.base(row, id: origin.id, ctx)
        e.title = origin.title
        e.text = origin.text
        e.lead = .crest(MBEventKit.rivalCrest(origin.party), greyed: true)
        e.companyID = origin.companyID == 0 ? nil : origin.companyID
        e.messageID = origin.messageID
        e.link = origin.companyID == 0 ? nil : .company(origin.companyID)
        return e
    }

    static let samples: [MBEventSample] = [
        MBEventSample(row: .buyerWalked, name: "buyerWalked", make: {
            sample(.buyerWalked, title: "Deal fell through", text: "Thomas Services walked away from the deal.", party: "Thomas Services", painting: "moment.deallost")
        }),
        MBEventSample(row: .contractLost, name: "contractLost", make: {
            sample(.contractLost, title: "Contract cancelled", text: "Thomas Services cancelled its contract with Albion Ltd.", party: "Thomas Services", painting: "moment.deallost")
        }),
        MBEventSample(row: .tenderLost, name: "tenderLost", make: {
            sample(.tenderLost, title: "Not awarded", text: "Thomas Services won the council tender for the new depot.", party: "Thomas Services", painting: nil)
        }),
        MBEventSample(row: .supplierEnded, name: "supplierEnded", make: {
            sample(.supplierEnded, title: "Supplier ended the supply", text: "Thomas Services will stop supplying Albion Ltd from next week.", party: "Thomas Services", painting: "moment.deallost")
        }),
    ]

    private static func origin(_ src: MBEventSource, _ ctx: MBEventContext) -> Origin? {
        switch src {
        case .message(let m):
            return Origin(id: "msg-\(m.id)", party: m.from, title: m.title, text: MBEventKit.firstSentence(m.body), companyID: m.companyID, messageID: m.id)
        case .journal(let j) where j.kind == .message:
            return Origin(id: "msg-\(j.messageID)", party: j.from, title: j.title, text: MBEventKit.firstSentence(j.body), companyID: j.companyID, messageID: j.messageID)
        case .journal(let j) where j.kind == .note:
            return Origin(id: "note-" + MBEventKit.stableID(j.title) + "-\(ctx.engine.state.week)", party: noteParty(j.title), title: "Deal fell through", text: j.title, companyID: j.companyID, messageID: nil)
        default:
            return nil
        }
    }

    private static func noteParty(_ note: String) -> String {
        guard let r = note.range(of: " walked away") else { return "" }
        return String(note[..<r.lowerBound])
    }

    private static func sample(_ row: EventRow, title: String, text: String, party: String, painting: String?) -> MBEvent {
        let spec = MBEventCatalog.spec(row)
        var e = MBEvent(id: "sample-" + row.rawValue, level: spec.level, family: spec.family, title: title, text: text)
        e.row = row
        e.feel = spec.feel
        e.sound = spec.sound
        e.painting = painting
        e.lead = .crest(MBEventKit.rivalCrest(party), greyed: true)
        return e
    }
}
