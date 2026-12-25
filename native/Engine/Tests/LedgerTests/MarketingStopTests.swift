import XCTest
import GameCore
import Countries
@testable import Businesses
@testable import Simulation

final class MarketingStopTests: XCTestCase {
    private func cafe() throws -> (GameEngine, Int, MarketingChannel) {
        var e = try ScenarioTests.engine()
        let id = ScenarioTests.start(&e, "cafe")
        ScenarioTests.play(&e, days: 14)
        let channel = try XCTUnwrap(e.marketingChannels(companyID: id).sorted { $0.id < $1.id }.first { $0.minimumWeeks <= 1 } ?? e.marketingChannels(companyID: id).sorted { $0.id < $1.id }.first)
        return (e, id, channel)
    }

    private func unlock(_ e: inout GameEngine, _ id: Int, _ channel: String) {
        e.update { s, _, _ in
            guard let i = s.companyIndex(id) else { return }
            var mkt = s.companies[i].value(CompanyKey.marketing)
            mkt[channel]["lock"] = .number(0)
            s.companies[i].set(CompanyKey.marketing, mkt)
        }
    }

    func testStoppingRunningAdvertisingAsksFirstAndSaysWhatIsLost() throws {
        var (e, id, c) = try cafe()
        XCTAssertNil(e.channelStopQuestion(companyID: id, channel: c.id), "nothing runs, nothing to ask")
        XCTAssertEqual(e.setCampaign(companyID: id, channel: c.id, weeklyBudget: 500), .done)
        unlock(&e, id, c.id)
        let q = try XCTUnwrap(e.channelStopQuestion(companyID: id, channel: c.id))
        XCTAssertEqual(q.title, "Stop \(c.name)?")
        XCTAssertTrue(q.message.contains("nothing more is spent"), q.message)
        XCTAssertFalse(e.runningMarketing(companyID: id).isEmpty, "asking stops nothing")
        XCTAssertEqual(e.setCampaign(companyID: id, channel: c.id, weeklyBudget: 0), .done)
        XCTAssertNil(e.channelStopQuestion(companyID: id, channel: c.id))
    }

    func testALockedChannelIsRefusedWithoutAQuestion() throws {
        var (e, id, c) = try cafe()
        XCTAssertEqual(e.setCampaign(companyID: id, channel: c.id, weeklyBudget: 500), .done)
        e.update { s, _, _ in
            guard let i = s.companyIndex(id) else { return }
            var mkt = s.companies[i].value(CompanyKey.marketing)
            mkt[c.id]["lock"] = .number(Double(s.week + 8))
            s.companies[i].set(CompanyKey.marketing, mkt)
        }
        XCTAssertNil(e.channelStopQuestion(companyID: id, channel: c.id))
    }
}
