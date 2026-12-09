import Foundation
import GameCore
import Businesses
import Simulation

@MainActor
enum MBPeopleJoinEvents {
    static func build(_ row: EventRow, _ src: MBEventSource, _ ctx: MBEventContext) -> MBEvent? {
        switch row {
        case .appointed: return appointed(src, ctx)
        case .serviceStory: return serviceStory(src, ctx)
        case .partnerJoins: return partnerJoins(src, ctx)
        default: return nil
        }
    }

    private struct Parts {
        var id: String
        var title: String
        var body: String
        var companyID: Int
        var message: Message?
    }

    private static func parts(_ src: MBEventSource, _ ctx: MBEventContext) -> Parts? {
        switch src {
        case .message(let m):
            return Parts(id: "msg-\(m.id)", title: m.title, body: m.body, companyID: m.companyID, message: m)
        case .journal(let j):
            let m = j.kind == .message ? MBEventKit.message(j.messageID, ctx) : nil
            let text = j.body.isEmpty ? j.title : j.body
            let id = m.map { "msg-\($0.id)" } ?? "note-" + MBEventKit.stableID(text) + "-\(ctx.engine.state.week)"
            return Parts(id: id, title: j.title, body: j.body, companyID: j.companyID, message: m)
        default:
            return nil
        }
    }

    private static func team(_ ctx: MBEventContext, companyID: Int, newcomer pid: Int?) -> MBTeamStrip? {
        guard let co = ctx.engine.state.company(companyID) else { return nil }
        var faces = MBEventKit.staffFaces(ctx, companyID: companyID, limit: 6)
        if let key = pid.flatMap({ ctx.engine.state.people[$0]?.faceKey }).map({ MBArtKey.face($0) }),
           let i = faces.firstIndex(where: { $0 == key }) {
            faces.remove(at: i)
        }
        faces = Array(faces.prefix(5))
        let countAfter = ctx.engine.state.staff(of: co).count + (co.managerID == nil ? 0 : 1)
        let wageAfter = ctx.engine.state.staff(of: co).reduce(0) { $0 + $1.monthlyWage } + (co.managerID == nil ? 0 : ctx.engine.state.managerWage(ofBusiness: co.id))
        let newcomerWage: Double
        if let pid, pid == co.managerID {
            newcomerWage = ctx.engine.state.managerWage(ofBusiness: co.id)
        } else {
            newcomerWage = ctx.engine.state.staff(of: co).first { $0.id == pid }?.monthlyWage ?? 0
        }
        return MBTeamStrip(
            faces: faces,
            countBefore: countAfter - 1,
            countAfter: countAfter,
            wageBefore: wageAfter - newcomerWage,
            wageAfter: wageAfter,
            currencyCode: MBEventKit.code(MBEventKit.currency(ctx, companyID: companyID))
        )
    }

    private static func newcomerID(_ m: Message?, _ managerID: Int?) -> Int? {
        if let m {
            let d: JSONValue = m.value("data")
            for k in ["sid", "npc", "pid"] where !d[k].isNull {
                return d[k].int
            }
        }
        return managerID
    }

    private static func appointed(_ src: MBEventSource, _ ctx: MBEventContext) -> MBEvent? {
        guard let p = parts(src, ctx) else { return nil }
        let pid = newcomerID(p.message, ctx.engine.state.company(p.companyID)?.managerID)
        var e = MBEventKit.base(.appointed, id: p.id, ctx)
        e.title = p.title
        e.text = MBEventKit.firstSentence(p.body)
        e.companyID = p.companyID
        let face = pid.flatMap { ctx.engine.state.people[$0]?.faceKey }.map { MBArtKey.face($0) }
        e.face = face
        e.lead = .portrait(face, size: .l, leaving: false)
        e.team = team(ctx, companyID: p.companyID, newcomer: pid)
        e.link = .companyAt(p.companyID, .staff)
        return e
    }

    private static func serviceStory(_ src: MBEventSource, _ ctx: MBEventContext) -> MBEvent? {
        guard let p = parts(src, ctx) else { return nil }
        var e = MBEventKit.base(.serviceStory, id: p.id, ctx)
        e.title = ""
        e.text = p.title
        e.companyID = p.companyID
        if let m = p.message { e.face = MBEventKit.face(of: m, ctx) }
        return e
    }

    private static func partnerJoins(_ src: MBEventSource, _ ctx: MBEventContext) -> MBEvent? {
        guard let p = parts(src, ctx) else { return nil }
        let text = p.body.isEmpty ? p.title : p.body
        let name = text.components(separatedBy: " joined ").first ?? ""
        var e = MBEventKit.base(.partnerJoins, id: p.id, ctx)
        e.title = name + " joined"
        e.text = text
        e.companyID = p.companyID
        let face = MBEventKit.face(named: name, companyID: 0, ctx)
        e.face = face
        e.lead = .portrait(face, size: .l, leaving: false)
        e.action = .groupEntity(companyID: p.companyID, section: "boardroom")
        return e
    }

    private static func sample(_ row: EventRow, _ name: String, _ fill: @escaping @MainActor (inout MBEvent) -> Void) -> MBEventSample {
        MBEventSample(row: row, name: name) {
            let spec = MBEventCatalog.spec(row)
            var e = MBEvent(id: "sample-" + name, level: spec.level, family: spec.family, title: "", text: "")
            e.row = row
            e.feel = spec.feel
            e.sound = spec.sound
            e.layout = spec.layout
            e.seal = spec.seal
            e.lead = .glyph(spec.glyph ?? spec.family.glyph)
            fill(&e)
            return e
        }
    }

    static let samples: [MBEventSample] = [
        sample(.appointed, "appointed") { e in
            let face = MBArtKey.face("c12")
            e.title = "Maria Lopez takes over Albion Ltd"
            e.text = "Maria Lopez is the new manager."
            e.companyID = 1
            e.face = face
            e.lead = .portrait(face, size: .l, leaving: false)
            e.team = MBTeamStrip(
                faces: ["c01", "c02", "c03", "c04", "c05"].map { MBArtKey.face($0) },
                countBefore: 6,
                countAfter: 7,
                wageBefore: 14_200,
                wageAfter: 16_900,
                currencyCode: "GBP"
            )
            e.link = .companyAt(1, .staff)
        },
        sample(.serviceStory, "serviceStory") { e in
            e.title = ""
            e.text = "Maria Lopez joined Albion Ltd."
            e.face = .face("c12")
        },
        sample(.partnerJoins, "partnerJoins") { e in
            let face = MBArtKey.face("c12")
            e.title = "Maria Lopez joined"
            e.text = "Maria Lopez joined Thomas Services."
            e.companyID = 1
            e.face = face
            e.lead = .portrait(face, size: .l, leaving: false)
            e.action = .groupEntity(companyID: 1, section: "boardroom")
        },
        sample(.hireSigned, "hireSigned") { e in
            let face = MBArtKey.face("c12")
            e.title = "Maria Lopez joined Albion Ltd"
            e.text = "Maria Lopez signed and starts on Monday."
            e.companyID = 1
            e.face = face
            e.lead = .portrait(face, size: .l, leaving: false)
        }
    ]
}
