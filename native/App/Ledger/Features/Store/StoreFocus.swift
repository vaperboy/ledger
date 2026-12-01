import Foundation

@MainActor
@Observable
final class StoreFocus {
    static let shared = StoreFocus()
    var target: String?
}
