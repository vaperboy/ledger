import AVFoundation
import XCTest
@testable import Ledger

final class MBSoundTests: XCTestCase {
    func testThirtyFourDistinctFiles() {
        let names = MBSoundCue.allFiles.map(\.fileName)
        XCTAssertEqual(names.count, 34)
        XCTAssertEqual(Set(names).count, 34)
        XCTAssertEqual(MBSoundCue.coinIn(.xl).fileName, "coin_in_l")
        XCTAssertEqual(MBSoundCue.coinOut(.xl).fileName, "coin_out_l")
    }

    func testBundledFilesAre48kMono() throws {
        for cue in MBSoundCue.allFiles {
            guard let url = Bundle.main.url(forResource: cue.fileName, withExtension: "caf") else { continue }
            let file = try AVAudioFile(forReading: url)
            XCTAssertEqual(file.fileFormat.sampleRate, 48_000, cue.fileName)
            XCTAssertEqual(file.fileFormat.channelCount, 1, cue.fileName)
        }
    }
}
