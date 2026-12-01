import SwiftUI

private struct PopupPriorityKey: EnvironmentKey { static let defaultValue: PopupPriority? = nil }
extension EnvironmentValues {
    var popupPriority: PopupPriority? {
        get { self[PopupPriorityKey.self] }
        set { self[PopupPriorityKey.self] = newValue }
    }
}
