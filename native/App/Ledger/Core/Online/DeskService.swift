import Foundation

struct DeskPriceRow: Decodable, Equatable, Hashable, Identifiable, Sendable {
    var seller: String
    var sellerName: String
    var companyKey: String
    var companyName: String
    var product: String
    var currency: String
    var price: Double
    var stock: Int

    var id: String { seller + ":" + companyKey + ":" + product }
}

struct DeskPricePost: Equatable, Hashable, Sendable {
    var companyKey: String
    var product: String
    var currency: String
    var price: Double
    var stock: Int

    var key: String { companyKey + ":" + product }
}

struct DeskRequestDraft: Equatable, Sendable {
    var kind: String
    var sellerID: String
    var sellerKey: String
    var buyerKey: String
    var product: String = ""
    var quantity: Int = 0
    var price: Double = 0
    var days: Int = 7
    var units: Double = 0
    var discount: Double = 0
    var weeks: Int = 0
    var payWeeks: Int = 0
    var reliability: Double = 0.8
    var share: Double = 0
    var trade: String = ""
    var cash: Double = 0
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
    var product: String
    var currency: String?
    var quantity: Int
    var price: Double?
    var counter: Double?
    var days: Int
    var units: Double
    var discount: Double
    var weeks: Int
    var payWeeks: Int
    var reliability: Double
    var share: Double
    var trade: String
    var delivered: Int
}

struct DeskCashReport: Equatable, Sendable {
    var companyKey: String
    var cash: Double
    var currency: String
}

protocol DeskService: AnyObject, Sendable {
    func priceLists(sellerID: String?, companyKey: String?) async throws -> [DeskPriceRow]
    func publish(_ prices: [DeskPricePost], removed: [DeskPricePost]) async throws
    func reportCash(_ report: DeskCashReport) async throws
    func send(_ draft: DeskRequestDraft) async throws -> String
    func inbox() async throws -> [DeskInboxRow]
    func acknowledge(_ ids: [String]) async throws
    func answer(requestID: String, action: String, counter: Double?) async throws
    func answerCounter(requestID: String, accept: Bool) async throws
    func deliver(requestID: String, units: Int) async throws
}

final class MockDeskService: DeskService, @unchecked Sendable {
    func priceLists(sellerID: String?, companyKey: String?) async throws -> [DeskPriceRow] { [] }
    func publish(_ prices: [DeskPricePost], removed: [DeskPricePost]) async throws {}
    func reportCash(_ report: DeskCashReport) async throws {}
    func send(_ draft: DeskRequestDraft) async throws -> String { throw OnlineError.offline }
    func inbox() async throws -> [DeskInboxRow] { [] }
    func acknowledge(_ ids: [String]) async throws {}
    func answer(requestID: String, action: String, counter: Double?) async throws {}
    func answerCounter(requestID: String, accept: Bool) async throws {}
    func deliver(requestID: String, units: Int) async throws {}
}
