import Foundation
import GameCore

public enum SaleListings {
    public static func canSell(_ s: GameState, companyID: Int) -> Bool {
        guard let co = s.company(companyID) else { return false }
        return (co.status == .open || co.status == .closed) && s.companies.filter { $0.status.isLive }.count > 0
    }

    public static func contractBlock(_ s: GameState, companyID: Int) -> String? {
        guard let co = s.company(companyID) else { return nil }
        let open = s.openContracts(ofBusiness: companyID)
        if open.contains(where: { $0.state == .late }) { return "\(co.name) is frozen until its late payments are paid." }
        if open.contains(where: { $0.workInProgress > 0 }) { return "Finish the building work at \(co.name) or pay it off before selling." }
        let used = Set(s.holdings.used(by: companyID).map(\.ref))
        if open.contains(where: { !$0.assets.allSatisfy(used.contains) }) { return "A payment contract of \(co.name) covers property that is not part of it. Pay it off first." }
        return nil
    }

    public static func boardBlock(_ s: GameState, companyID: Int) -> String? {
        guard let co = s.company(companyID) else { return nil }
        let members = co.value("jv")["members"].array
        guard members.contains(where: { $0["id"].string != "me" }) else { return nil }
        if (s.rest["jvgo"]?.int ?? 0) == companyID { return nil }
        return "\(co.name) has partners. It is sold only when a board meeting votes for it."
    }

    public static func request(_ s: inout GameState, companyID: Int) -> Bool {
        guard canSell(s, companyID: companyID), boardBlock(s, companyID: companyID) == nil else { return false }
        var ids = s.rest[StateKey.listingRequests]?.array ?? []
        if ids.contains(where: { $0.int == companyID }) { return true }
        ids.append(.number(Double(companyID)))
        s.rest[StateKey.listingRequests] = .array(ids)
        return true
    }

    public static func requested(_ s: GameState) -> [Int] { (s.rest[StateKey.listingRequests]?.array ?? []).map { $0.int } }

    public static func clearRequests(_ s: inout GameState) { s.rest[StateKey.listingRequests] = nil }
}
