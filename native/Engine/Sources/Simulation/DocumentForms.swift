import Foundation
import GameCore
import Countries
import Finance
import Businesses

public struct DocumentForm: Equatable, Sendable {
    public var id: String
    public var name: String
    public var issuer: String
    public var note: String
    public var fee: Double
    public var weeks: Int
    public var status: String
    public var answerWeek: Int?
    public var renewsWeek: Int? = nil
    public var renewalDue: Bool = false
    public var renewalFee: Double = 0
    public var validUntilWeek: Int? = nil
    public var weeksValid: Int? = nil
    public var renewalSoon: Bool { !renewalDue && renewalFee > 0 && (weeksValid ?? .max) <= DocumentForm.noticeWeeks }
    public static let noticeWeeks = 8
}

public struct LicenceLine: Equatable, Identifiable, Sendable {
    public var id: String
    public var form: DocumentForm
    public var unlocks: [String]
    public var required: Bool = false
    public var together: [String] = []
}

public struct LicenceCount: Equatable, Sendable {
    public var held: Int
    public var total: Int
    public var words: String { "\(held) of \(total) held" }
}

public extension GameEngine {
    func documentForm(companyID: Int, documentID: String) -> DocumentForm? {
        guard let co = state.company(companyID), let bd = data.catalog[co.type] else { return nil }
        let w = World(state: state, data: data)
        guard let dd = Documents.definition(documentID, country: w.country(co), tables: data.catalog.tables) else { return nil }
        let d = co.value(CompanyKey.documents)[documentID]
        var form = DocumentForm(id: documentID, name: dd.name, issuer: dd.issuer, note: dd.note, fee: Documents.cost(documentID, company: co, bd, w),
                                weeks: Documents.waitWeeks(documentID, definition: dd, company: co, w), status: d["st"].string, answerWeek: d["done"].isNull ? nil : d["done"].int)
        if form.status == "ok" && dd.renewalCost > 0 && !d["ok"].isNull {
            let bought = d["ok"].int
            form.renewsWeek = bought + 52 * (max(0, state.week - bought) / 52 + 1)
            form.renewalDue = d["due"].double > 0
            form.renewalFee = Documents.renewalCost(documentID, company: co, w)
            let until: Int = form.renewalDue ? state.week + max(0, 5 - Int(saturating: d["due"].double)) : form.renewsWeek ?? state.week
            form.validUntilWeek = until
            form.weeksValid = max(0, until - state.week)
        }
        return form
    }

    mutating func applyForDocument(companyID: Int, documentID: String) -> Documents.ApplyResult {
        var r = Documents.ApplyResult.alreadyHeld
        update { s, d, _ in r = Documents.applySigned(documentID, companyID: companyID, state: &s, data: d) }
        return r
    }

    func licenceCount(companyID: Int) -> LicenceCount {
        let lines = licences(companyID: companyID)
        return LicenceCount(held: lines.filter { $0.form.status == "ok" }.count, total: lines.count)
    }

    func licences(companyID: Int) -> [LicenceLine] {
        guard let co = state.company(companyID), co.status == .open, let bd = data.catalog[co.type] else { return [] }
        var byDoc: [String: [String]] = [:]
        var sharing: [String: Set<String>] = [:]
        for knob in bd.knobs {
            for o in knob.options {
                for id in o.requiredDocs {
                    byDoc[id, default: []].append(o.name)
                    sharing[id, default: []].formUnion(o.requiredDocs.filter { $0 != id })
                }
            }
        }
        let needed: Set<String> = Set(Documents.needed(co, bd, World(state: state, data: data)))
        return byDoc.keys.sorted().compactMap { id -> LicenceLine? in
            guard let f = documentForm(companyID: companyID, documentID: id) else { return nil }
            let others: [String] = (sharing[id] ?? []).sorted().compactMap { documentForm(companyID: companyID, documentID: $0)?.name }
            return LicenceLine(id: id, form: f, unlocks: byDoc[id] ?? [], required: needed.contains(id), together: others)
        }
    }
}
