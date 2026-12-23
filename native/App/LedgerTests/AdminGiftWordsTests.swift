import XCTest
@testable import Ledger

final class AdminGiftWordsTests: XCTestCase {
    func testTheGiftCodeNoteDoesNotSendPlayersToAPageThatIsNotThere() {
        XCTAssertFalse(AdminGiftWords.newCodeNote.contains("Settings"))
        XCTAssertFalse(AdminGiftWords.newCodeNote.contains("Redeem code"))
        XCTAssertTrue(AdminGiftWords.newCodeNote.contains("once"))
    }
}
