import SwiftUI
import Countries

enum FoundingMoment {
    struct Summary {
        var companyName: String
        var tradeID: String
        var tradeName: String
        var cityName: String
        var cost: Double
        var cashBefore: Double
        var cashAfter: Double
        var loan: Double
        var currency: Currency
        var dateText: String
        var first: Bool
        var companyID: Int?
        var opensLine: String
    }
}

@MainActor
@Observable
final class FoundingCenter {
    static let shared = FoundingCenter()

    var engineReady = true
    private(set) var summary: FoundingMoment.Summary?
    private(set) var companyID: Int?

    func begin(_ s: FoundingMoment.Summary) { summary = s }

    func attach(companyID: Int) { self.companyID = companyID }

    func landed() {
        summary = nil
        companyID = nil
        engineReady = true
    }
}
