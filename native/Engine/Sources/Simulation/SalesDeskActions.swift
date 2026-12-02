import Foundation
import GameCore
import Businesses

public struct DeskStaffMember: Identifiable, Equatable, Sendable {
    public var id: Int
    public var name: String
    public var role: String
}

public struct SalesDeskSummary: Equatable, Sendable {
    public var companyID: Int
    public var companyName: String
    public var products: [DeskProduct]
    public var open: [DeskRequest]
    public var accepted: [DeskRequest]
    public var closed: [DeskRequest]
    public var rules: DeskRules
    public var managerID: Int?
    public var managerName: String?
    public var storagePerWeek: Double
    public var unsoldUnits: Int
    public var staff: [DeskStaffMember]
    public var week: Int
}

public extension GameEngine {
    func salesDesk(companyID: Int) -> SalesDeskSummary? {
        guard let co = state.company(companyID), let bd = data.catalog[co.type], SalesDesk.eligible(co, bd) else { return nil }
        let products = SalesDesk.products(state, companyID: companyID, data: data)
        let all = SalesDesk.requests(state, companyID: companyID)
        let managerID = SalesDesk.managerID(state, companyID: companyID)
        return SalesDeskSummary(companyID: companyID, companyName: co.name, products: products,
                                open: all.filter { $0.status == .open || $0.status == .countered },
                                accepted: all.filter { $0.status == .accepted },
                                closed: all.filter { $0.status == .delivered || $0.status == .declined || $0.status == .lapsed || $0.status == .short },
                                rules: SalesDesk.rules(state, companyID: companyID), managerID: managerID,
                                managerName: managerID.flatMap { state.people[$0]?.name },
                                storagePerWeek: products.reduce(0) { $0 + ($1.listPrice == nil ? 0 : $1.storagePerWeek) },
                                unsoldUnits: products.reduce(0) { $0 + ($1.listPrice == nil ? 0 : $1.stock) },
                                staff: state.people.values.filter { $0.employerID == companyID }.sorted { $0.id < $1.id }.map { DeskStaffMember(id: $0.id, name: $0.name, role: $0.role) },
                                week: state.week)
    }

    @discardableResult
    mutating func setDeskPrice(companyID: Int, product: String, price: Double) -> ActionResult {
        var why: String?
        update { s, d, _ in why = SalesDesk.setPrice(&s, companyID: companyID, product: product, price: price, data: d) }
        return why.map { ActionResult.refused($0) } ?? .done
    }

    mutating func removeDeskPrice(companyID: Int, product: String) {
        update { s, _, _ in SalesDesk.removePrice(&s, companyID: companyID, product: product) }
    }

    @discardableResult
    mutating func setDeskRules(companyID: Int, rules: DeskRules) -> ActionResult {
        var why: String?
        update { s, _, _ in why = SalesDesk.setRules(&s, companyID: companyID, rules: rules) }
        return why.map { ActionResult.refused($0) } ?? .done
    }

    @discardableResult
    mutating func setDeskManager(companyID: Int, personID: Int?) -> ActionResult {
        var why: String?
        update { s, _, _ in why = SalesDesk.setManager(&s, companyID: companyID, personID: personID) }
        return why.map { ActionResult.refused($0) } ?? .done
    }

    @discardableResult
    mutating func acceptDeskRequest(companyID: Int, requestID: String) -> ActionResult {
        var why: String?
        update { s, _, _ in why = SalesDesk.accept(&s, companyID: companyID, requestID: requestID) }
        return why.map { ActionResult.refused($0) } ?? .done
    }

    @discardableResult
    mutating func declineDeskRequest(companyID: Int, requestID: String) -> ActionResult {
        var why: String?
        update { s, _, _ in why = SalesDesk.decline(&s, companyID: companyID, requestID: requestID) }
        return why.map { ActionResult.refused($0) } ?? .done
    }

    @discardableResult
    mutating func counterDeskRequest(companyID: Int, requestID: String, price: Double) -> ActionResult {
        var why: String?
        update { s, _, _ in why = SalesDesk.counter(&s, companyID: companyID, requestID: requestID, price: price) }
        return why.map { ActionResult.refused($0) } ?? .done
    }

    @discardableResult
    mutating func answerDeskCounter(companyID: Int, requestID: String, accept: Bool) -> ActionResult {
        var why: String?
        update { s, _, _ in why = SalesDesk.answerCounter(&s, companyID: companyID, requestID: requestID, accept: accept) }
        return why.map { ActionResult.refused($0) } ?? .done
    }

    @discardableResult
    mutating func receiveDeskRequest(companyID: Int, request: DeskIncoming) -> String? {
        var id: String?
        update { s, d, _ in id = SalesDesk.receive(&s, companyID: companyID, request: request, data: d) }
        return id
    }

    @discardableResult
    mutating func receiveDeskCounter(companyID: Int, requestID: String, seller: String, product: String, quantity: Int, price: Double) -> Bool {
        var ok = false
        update { s, d, _ in ok = SalesDesk.receiveCounter(&s, companyID: companyID, requestID: requestID, seller: seller, product: product, quantity: quantity, price: price, data: d) }
        return ok
    }

    @discardableResult
    mutating func closeDeskRequest(companyID: Int, requestID: String) -> Bool {
        var ok = false
        update { s, _, _ in ok = SalesDesk.close(&s, companyID: companyID, requestID: requestID) }
        return ok
    }

    var deskReplies: [DeskReplyItem] { SalesDesk.replies(state) }

    mutating func clearDeskReplies(_ done: [DeskReplyItem]) {
        let keys = Set(done.map { $0.key })
        update { s, _, _ in SalesDesk.clearReplies(&s, keys: keys) }
    }

    func deskRequest(companyID: Int, requestID: String) -> DeskRequest? {
        SalesDesk.requests(state, companyID: companyID).first { $0.id == requestID }
    }
}
