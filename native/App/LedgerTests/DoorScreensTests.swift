import XCTest
import GameCore
import Property
import Simulation
@testable import Ledger

@MainActor
final class DoorScreensTests: XCTestCase {
    private let party = MBTalkParty(name: "Dana Reyes", role: "Friend")

    private func talk(_ messages: [MBChatMessage]) -> MBTalk {
        MBTalk(id: "t", kind: .deal, party: party, title: "Dana", status: .waiting, messages: messages)
    }

    func testTheReadMarkReachesYourLastMessage() {
        var mine = MBChatMessage(id: "local", kind: .yours, text: "Deal?", delivery: .sent)
        var model = TalkModel(talk: talk([mine]))
        mine.receipt = "Delivered"
        model.absorb(talk([mine]))
        XCTAssertEqual(model.messages.last?.receipt, "Delivered")
        mine.receipt = "Read"
        model.absorb(talk([mine]))
        XCTAssertEqual(model.messages.last?.receipt, "Read")
    }

    func testTheNewDoorsHaveTheirWords() {
        XCTAssertEqual(HeadOfficeWords.briefing("off"), "None")
        XCTAssertEqual(HeadOfficeWords.question(HeadOfficeWords.assistant), "Who should be your right hand?")
        XCTAssertEqual(CompanyVansCard.line(0), "This business owns no van or truck")
        XCTAssertEqual(CompanyVansCard.line(2), "2 vans and trucks owned")
        XCTAssertEqual(CityPlaceWords.reserved, "Reserved for new players")
        XCTAssertTrue(CityPlaceWords.taxRules().contains("stays empty"))
    }

    func testAFreePlaceIsNamedByWhatYouCanDoWithIt() {
        XCTAssertEqual(CityPlaceWords.heading(.farm, floorM2: 900, residents: 0, free: true, building: false, address: "A 1"), "Farm to rent, A 1")
        XCTAssertEqual(CityPlaceWords.heading(.emptyPlot, floorM2: 0, residents: 0, free: true, building: false, address: "A 1"), "Empty plot, A 1")
        XCTAssertEqual(CityPlaceWords.heading(.house, floorM2: 160, residents: 4, free: true, building: false, address: "A 1"), "House for sale, A 1")
        XCTAssertEqual(CityPlaceWords.heading(.house, floorM2: 338, residents: 8, free: true, building: false, address: "A 1"), "Block of flats for sale, A 1")
        XCTAssertEqual(CityPlaceWords.heading(.emptyPlot, floorM2: 0, residents: 0, free: false, building: true, address: "A 1"), "Building here, A 1")
        XCTAssertEqual(CityPlaceWords.freeState(.house, floorM2: 338, residents: 8), "The city owns it. 8 people rent here")
        XCTAssertEqual(CityPlaceWords.freeState(.house, floorM2: 30, residents: 0), "Free, the city sells it")
        XCTAssertEqual(CityPlaceWords.freeState(.farm, floorM2: 900, residents: 0), "Empty. Rent it from the city")
        XCTAssertEqual(CityPlaceWords.homes(residents: 8), "4 homes, 8 people")
        XCTAssertEqual(CityPlaceWords.plotSize(landM2: 291, price: "126k kr"), "291 m\u{00B2}, costs 126k kr")
    }

    func testAHouseIsNeverOfferedToACompany() {
        XCTAssertEqual(CityPlaceWords.cardButton(.house, free: true, hardToStaff: false), "See this house")
        XCTAssertEqual(CityPlaceWords.cardButton(.office, free: true, hardToStaff: false), "Rent this place")
        XCTAssertEqual(CityPlaceWords.cardButton(.office, free: true, hardToStaff: true), "Rent it anyway")
        XCTAssertFalse(CityPlaceWords.suggestsBusiness(.house, floorM2: 338))
        XCTAssertTrue(CityPlaceWords.suggestsBusiness(.office, floorM2: 338))
    }

    func testAPlotPageSaysOnlyWhatIsTrueForLand() {
        XCTAssertFalse(CityPlaceWords.offersFunding(mine: true, floorM2: 0, ownLand: true, building: true))
        XCTAssertTrue(CityPlaceWords.offersFunding(mine: true, floorM2: 0, ownLand: true, building: false))
        XCTAssertEqual(CityPlaceWords.allowedCount(13), "Can build 13 kinds here")
        XCTAssertEqual(CityPlaceWords.taxLabel(floorM2: 0), "land tax at the start")
        XCTAssertEqual(CityPlaceWords.taxLabel(floorM2: 90), "land tax a game month")
        XCTAssertEqual(CityPlaceWords.protect(floorM2: 0), "Protect against damage")
        XCTAssertEqual(CityReasonList.icon(good: false), .close)
    }

    func testResidentsAndWhoWouldLiveHereAreWordedPlainly() {
        XCTAssertEqual(CityResidentWords.row(age: 37, job: "Accountant", note: "works nearby"), "Age 37, accountant, works nearby")
        XCTAssertEqual(CityResidentWords.row(age: 37, job: "", note: ""), "Age 37")
        XCTAssertEqual(CityResidentWords.line(people: 8, shopping: 3), "8 people live here. 3 shop with you.")
        XCTAssertEqual(CityResidentWords.line(people: 1, shopping: 0), "1 person lives here.")
        XCTAssertEqual(CityWantsWords.headline, "Who would live here")
        XCTAssertEqual(CityWantsWords.caption, "Out of every 100 who would move in")
        XCTAssertEqual(Set([CityWantsWords.icon(.family), CityWantsWords.icon(.worker), CityWantsWords.icon(.older), CityWantsWords.icon(.student)]).count, 4)
    }
}
