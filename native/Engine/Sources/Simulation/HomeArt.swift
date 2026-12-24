import Foundation
import Countries

public enum CarAngle: String, Sendable { case se, nw }

public struct DriveSpot: Equatable, Sendable {
    public var x: Double
    public var y: Double
    public var width: Double
    public var angle: CarAngle
    public var shadowWidth: Double
    public var shadowHeight: Double
    public var shadowOpacity: Double

    public init(x: Double, y: Double, width: Double, angle: CarAngle = .se, shadowWidth: Double = 0.9, shadowHeight: Double = 0.18, shadowOpacity: Double = 0.34) {
        self.x = x
        self.y = y
        self.width = width
        self.angle = angle
        self.shadowWidth = shadowWidth
        self.shadowHeight = shadowHeight
        self.shadowOpacity = shadowOpacity
    }
}

public enum HomeArt {
    public static let regions = ["nordic", "europe", "usa", "warm"]
    public static let driveRatio = 1.5
    public static let carRatio = 1.6

    public static func region(countryCode: String) -> String {
        switch countryCode {
        case "NO", "SE", "DK", "FI", "IS": return "nordic"
        case "US", "CA": return "usa"
        case "ES", "PT", "IT", "GR", "AE", "BR", "MX", "IN", "TH", "ID", "AU", "ZA", "EG", "SG": return "warm"
        default: return "europe"
        }
    }

    public static func homeKey(countryCode: String, tier: Int) -> String { "home.\(region(countryCode: countryCode)).\(min(5, max(1, tier)))" }
    public static func driveKey(countryCode: String, tier: Int) -> String { "drive.\(region(countryCode: countryCode)).\(min(5, max(1, tier)))" }
    public static func carKey(_ style: CarStyle, angle: CarAngle) -> String { "car.\(style.rawValue).\(angle.rawValue)" }
    public static func roomKey(_ room: HomeRoomID, furniture: String) -> String { "room.\(room.rawValue).\(furniture)" }

    public static func spots(tier: Int) -> [DriveSpot] {
        switch min(5, max(1, tier)) {
        case 1, 2: return [DriveSpot(x: 0.68, y: 0.84, width: 0.34)]
        case 3: return [DriveSpot(x: 0.72, y: 0.85, width: 0.32)]
        case 4: return [DriveSpot(x: 0.52, y: 0.83, width: 0.27), DriveSpot(x: 0.79, y: 0.88, width: 0.30)]
        default: return [DriveSpot(x: 0.22, y: 0.89, width: 0.27, angle: .nw), DriveSpot(x: 0.50, y: 0.82, width: 0.23), DriveSpot(x: 0.73, y: 0.86, width: 0.26),
                         DriveSpot(x: 0.90, y: 0.92, width: 0.28)]
        }
    }
}
