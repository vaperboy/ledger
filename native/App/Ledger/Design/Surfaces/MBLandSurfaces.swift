import SwiftUI

extension View {
    func mbMapShadow() -> some View {
        shadow(color: MBAppLook.land.ink.opacity(0.2), radius: MB.Space.snug, y: MB.Space.xxs)
    }

    func mbSheetShadow() -> some View {
        shadow(color: MBAppLook.land.ink.opacity(0.14), radius: MB.Space.m, y: -MB.Space.xs)
    }

    func mbPaperShadow() -> some View {
        shadow(color: MB.shadowInk.opacity(0.4), radius: MB.Space.xl, y: MB.Space.m)
    }
}
