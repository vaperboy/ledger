import SwiftUI

enum PageChrome {
    static func look(_ path: [NavRoute]) -> MBAppLook? {
        path.compactMap { (r: NavRoute) -> MBAppLook? in r.look }.last
    }

    static func darkStatusText(tab: AppTab, path: [NavRoute], mapShown: Bool = false) -> Bool {
        if path.last?.coloursOf != nil { return false }
        if let look = look(path) { return look.id != MBAppLook.contractPaper.id && look.isLight }
        return tab == .build && !(mapShown && path.isEmpty)
    }

    static func floor(path: [NavRoute], offSheet: Bool = false) -> Color? {
        guard let look = look(path) else { return nil }
        if look.id == MBAppLook.contractPaper.id { return MBPaperTone.desk }
        if case .findLand = path.last { return MBAppLook.place().raised }
        guard look.id == MBAppLook.bank.id, !offSheet else { return nil }
        if case .loanTalk = path.last { return MBAppLook.bankSheet.well }
        return MBAppLook.bankSheet.ground
    }
}
