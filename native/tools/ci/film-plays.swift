import AVFoundation
import Foundation

let path: String = CommandLine.arguments.dropFirst().first ?? ""
let asset = AVURLAsset(url: URL(fileURLWithPath: path))
let seconds: Double = (try? await asset.load(.duration).seconds) ?? 0
exit(seconds.isFinite && seconds > 1 ? 0 : 1)
