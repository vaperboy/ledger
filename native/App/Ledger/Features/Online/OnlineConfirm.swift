import SwiftUI

extension PendingAction {
    static func online(title: String, effect: String, button: String, risk: String = "", destructive: Bool = false,
                       tone: MBConfirmTone = .info, icon: String? = nil, run: @escaping () -> Void) -> PendingAction {
        PendingAction(title: title, message: "If you do this, " + effect, button: button, destructive: destructive, alwaysAsk: true,
                      risk: risk, tone: tone, icon: icon, run: run)
    }
}
