import XCTest
import GameCore

final class NameFilterTests: XCTestCase {
    func testCleanTextPasses() {
        for text in ["Grape House", "Scunthorpe Steel", "Shitake Farm", "Therapist & Co", "Ashkenazi Bakery", "Snigger Toys", "Skunk Works", "Peacock Hotel", "Essex Motors", "Grapes", "Analyst Desk", "Penistone Mills", "Cumberland", "Raper Sons", "Kuko Coffee", "Putaway Storage", "Hello World", "A B C Trading", "Fagerborg Frisør", "Hora Clocks", "Dickson", "Mercado Central"] {
            XCTAssertFalse(NameFilter.isBlocked(text), text)
        }
    }

    func testRudeTextIsRefused() {
        for text in ["what a b1tch", "Sh1t House", "F U C K", "s.h.i.t", "BigBitch Ltd", "Motherfuckers", "n1gger", "Grapist rape", "Das ist Scheiße", "Puta Madre", "Horunge AS", "Kurwa", "Vaffanculo", "Jævla butikk", "Enculé", "MERDE", "caralho", "klootzak bv", "Fitta", "asshole bank"] {
            XCTAssertTrue(NameFilter.isBlocked(text), text)
        }
    }
}
