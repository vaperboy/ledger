import SwiftUI

/// Short player wording for online problems, so system error text never reaches the screen.
enum OnlineWords {
    static let loadFailed = "Could not load this. Check your connection and try again."

    static func friendly(_ error: Error) -> String {
        if let e = error as? OnlineError, let text = e.errorDescription { return text }
        if error is URLError { return "Could not reach the server. Check your connection and try again." }
        return "That did not go through. Please try again."
    }
}
