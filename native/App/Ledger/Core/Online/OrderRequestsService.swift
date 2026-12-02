import Foundation

struct OrderRequestDraft: Equatable, Sendable {
    var kind: String
    var companyKey: String
    var targetID: String
    var targetCompanyKey: String
    var trade: String = ""
    var units: Double = 0
    var discount: Double = 0
    var weeks: Int = 0
    var payWeeks: Int = 0
    var reliability: Double = 0.8
    var share: Double = 0
}

struct OrderRequestIncoming: Decodable, Equatable, Sendable {
    var id: String
    var kind: String
    var companyKey: String
    var name: String
    var fromBot: Bool
    var trade: String
    var units: Double
    var discount: Double
    var weeks: Int
    var payWeeks: Int
    var reliability: Double
    var share: Double
}

struct OrderRequestAnswered: Decodable, Equatable, Sendable {
    var id: String
    var name: String
    var status: String
}

struct OrderRequestInbox: Decodable, Equatable, Sendable {
    var incoming: [OrderRequestIncoming]
    var answers: [OrderRequestAnswered]
}

protocol OrderRequestsService: AnyObject, Sendable {
    func inbox() async throws -> OrderRequestInbox
    func acknowledge(incoming: [String], answers: [String]) async throws
    func answer(requestID: String, accepted: Bool) async throws
    func send(_ draft: OrderRequestDraft) async throws
}

final class MockOrderRequestsService: OrderRequestsService, @unchecked Sendable {
    func inbox() async throws -> OrderRequestInbox { OrderRequestInbox(incoming: [], answers: []) }
    func acknowledge(incoming: [String], answers: [String]) async throws {}
    func answer(requestID: String, accepted: Bool) async throws {}
    func send(_ draft: OrderRequestDraft) async throws { throw OnlineError.offline }
}
