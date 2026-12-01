import SwiftUI

extension Motion {
    @MainActor static func fill(_ reduceMotion: Bool) -> Animation? { reduceMotion ? nil : Motion.quickAnimation }
}
