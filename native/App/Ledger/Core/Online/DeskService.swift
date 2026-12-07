import Foundation

struct DeskRequestDraft: Equatable, Sendable {
    var kind: String
    var sellerID: String
    var sellerKey: String
    var buyerKey: String
    var product: String = ""
    var quantity: Int = 0
    var price: Double = 0
    var units: Double = 0
    var discount: Double = 0
    var weeks: Int = 0
    var payWeeks: Int = 0
    var reliability: Double = 0.8
    var share: Double = 0
    var trade: String = ""
}

struct DeskInboxRow: Decodable, Equatable, Sendable {
    var id: String
    var role: String
    var kind: String
    var status: String
    var companyKey: String
    var partyKey: String
    var otherName: String
    var fromBot: Bool
    var otherPerson: String?
    var otherID: String?
    var product: String
    var currency: String?
    var quantity: Int
    var price: Double?
    var counter: Double?
    var units: Double
    var discount: Double
    var weeks: Int
    var generosity: String?
    var need: Int?
    var payWeeks: Int
    var reliability: Double
    var share: Double
    var trade: String
}

protocol DeskService: AnyObject, Sendable {
    func send(_ draft: DeskRequestDraft) async throws -> String
    func inbox() async throws -> [DeskInboxRow]
    func acknowledge(_ ids: [String]) async throws
    func answer(requestID: String, action: String, counter: Double?) async throws
    func answerCounter(requestID: String, accept: Bool) async throws
    func endSupply(requestID: String) async throws
}

final class MockDeskService: DeskService, @unchecked Sendable {
    func send(_ draft: DeskRequestDraft) async throws -> String { throw OnlineError.offline }
    func inbox() async throws -> [DeskInboxRow] { [] }
    func acknowledge(_ ids: [String]) async throws {}
    func answer(requestID: String, action: String, counter: Double?) async throws {}
    func answerCounter(requestID: String, accept: Bool) async throws {}
    func endSupply(requestID: String) async throws {}
}
