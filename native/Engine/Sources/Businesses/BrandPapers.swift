import Foundation
import GameCore
import Countries
import Employees
import Finance

public enum BrandPapers {

    static let extraDocuments: [String: JSONValue] = [
        "trademark": .array(["Trademark registration", "Intellectual property office", 4200, 6, 0, "Registers the brand name so nobody else can use it. The office reviews it for 4 to 8 weeks."]),
        "ops_manual": .array(["Operations manual", "Written by your own team", 900, 3, 0, "How every location is run, written by you or your manager over a few weeks. No authority reviews it."]),
        "fran": .array(["Franchise disclosure document", "Franchise lawyer", 25000, 6, 0, "Prepared with a lawyer: describes the concept, fees, support and obligations. It must be signed and reviewed."]),
        "fran_op": .array(["Franchise operating agreement", "Franchisor", 0, 0, 0, "Your signed agreement with the brand."]),
    ]

    public enum RequirementStatus: String, Equatable, Sendable { case done, waiting, missing }

    public struct Requirement: Equatable, Sendable, Identifiable {
        public var id: String { key }
        public var key: String
        public var title: String
        public var ok: Bool
        public var detail: String
        public var status: RequirementStatus
        public init(title: String, ok: Bool, detail: String, key: String? = nil, status: RequirementStatus? = nil) {
            self.title = title; self.ok = ok; self.detail = detail; self.key = key ?? title
            self.status = status ?? (ok ? .done : .missing)
        }
    }

    static func grantPapers(_ s: inout GameState, _ i: Int, _ ids: [String]) {
        var docs = s.companies[i].value(CompanyKey.documents)
        for id in ids where docs[id]["st"].string != "ok" {
            docs[id] = .object(["st": "ok", "done": .number(Double(s.week)), "ok": .number(Double(s.week)), "w0": .number(Double(s.week))])
        }
        s.companies[i].set(CompanyKey.documents, docs)
    }
}
