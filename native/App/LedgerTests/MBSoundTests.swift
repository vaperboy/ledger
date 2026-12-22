import AVFoundation
import XCTest
@testable import Ledger

final class MBSoundTests: XCTestCase {
    func testThirtyThreeDistinctFiles() {
        let names = MBSoundCue.allFiles.map(\.fileName)
        XCTAssertEqual(names.count, 33)
        XCTAssertEqual(Set(names).count, 33)
        XCTAssertEqual(MBSoundCue.coinIn(.xl).fileName, "coin_in_l")
        XCTAssertEqual(MBSoundCue.coinOut(.xl).fileName, "coin_out_l")
    }

    func testEveryCueHasASoundFileInResources() {
        let sounds = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Ledger/Resources/Sounds")
        for cue in MBSoundCue.allFiles {
            let file = sounds.appendingPathComponent("\(cue.fileName).caf")
            XCTAssertTrue(FileManager.default.fileExists(atPath: file.path), cue.fileName)
        }
    }

    func testBundledFilesAre48kMono() throws {
        for cue in MBSoundCue.allFiles {
            let url = try XCTUnwrap(Bundle.main.url(forResource: cue.fileName, withExtension: "caf"), cue.fileName)
            let file = try AVAudioFile(forReading: url)
            XCTAssertEqual(file.fileFormat.sampleRate, 48_000, cue.fileName)
            XCTAssertEqual(file.fileFormat.channelCount, 1, cue.fileName)
        }
    }
}
