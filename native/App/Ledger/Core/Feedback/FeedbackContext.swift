import Foundation
import UIKit

extension FeedbackDevice {
    static let deviceLimit = 60
    static let osLimit = 30
    static let buildLimit = 30

    static func make(machine: String, systemVersion: String, shortVersion: String, buildNumber: String) -> FeedbackDevice {
        let build: String = buildNumber.isEmpty ? shortVersion : shortVersion + " (" + buildNumber + ")"
        return FeedbackDevice(device: String(machine.prefix(deviceLimit)), os: String(systemVersion.prefix(osLimit)), build: String(build.prefix(buildLimit)))
    }

    @MainActor static func current() -> FeedbackDevice {
        var info = utsname()
        uname(&info)
        let machine: String = withUnsafeBytes(of: &info.machine) { (raw: UnsafeRawBufferPointer) -> String in
            String(decoding: raw.prefix { (b: UInt8) -> Bool in b != 0 }, as: UTF8.self)
        }
        let bundle: [String: Any] = Bundle.main.infoDictionary ?? [:]
        return make(machine: machine, systemVersion: UIDevice.current.systemVersion,
                    shortVersion: bundle["CFBundleShortVersionString"] as? String ?? "", buildNumber: bundle["CFBundleVersion"] as? String ?? "")
    }
}
