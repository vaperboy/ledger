import SwiftUI

extension MB {
    static let metalHi = Color(hex: 0x6E5A30)
    static let metalTop = Color(hex: 0x54431F)
    static let metalMid = Color(hex: 0x382C15)
    static let metalLow = Color(hex: 0x1C160C)
    static let metalFace = LinearGradient(
        stops: [
            .init(color: metalHi, location: 0),
            .init(color: metalTop, location: 0.28),
            .init(color: metalMid, location: 0.62),
            .init(color: metalLow, location: 1),
        ],
        startPoint: .topLeading, endPoint: .bottomTrailing)
    static let metalStreak = Color(hex: 0xFFF6E0, opacity: 0.08)
    static let metalGlint = Color(hex: 0xFFF6E0, opacity: 0.05)
    static let metalShade = Color(hex: 0x0B0906, opacity: 0.45)
    static let metalFoot = Color(hex: 0x0B0906, opacity: 0.35)
    static let metalRim = LinearGradient(
        stops: [
            .init(color: Color(hex: 0xFFF6E0, opacity: 0.62), location: 0),
            .init(color: Color(hex: 0xFFF6E0, opacity: 0.10), location: 0.45),
            .init(color: Color(hex: 0xF0D49A, opacity: 0.34), location: 1),
        ],
        startPoint: .topLeading, endPoint: .bottomTrailing)
    static let metalInnerRim = Color(hex: 0xFFFFFF, opacity: 0.10)
    static let metalPill = Color(hex: 0x090807, opacity: 0.72)

    static let glassPanelBase = Color(hex: 0x141312, opacity: 0.94)
    static let glassPanelSheen = LinearGradient(
        colors: [Color(hex: 0xFFFFFF, opacity: 0.07), Color(hex: 0xFFFFFF, opacity: 0)],
        startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.55))
    static let glassPanelRim = LinearGradient(
        stops: [
            .init(color: Color(hex: 0xFFFFFF, opacity: 0.26), location: 0),
            .init(color: Color(hex: 0xFFFFFF, opacity: 0.05), location: 0.45),
            .init(color: Color(hex: 0xF0D49A, opacity: 0.20), location: 1),
        ],
        startPoint: .topLeading, endPoint: .bottomTrailing)
    static let glassButtonFill = Color(hex: 0x1A1917)
    static let glassButtonRim = LinearGradient(
        colors: [Color(hex: 0xFFFFFF, opacity: 0.30), Color(hex: 0xFFFFFF, opacity: 0.06)],
        startPoint: .top, endPoint: .bottom)

    static let chartLine = Color(hex: 0xF0D49A)
    static let chartGlow = Color(hex: 0xF0D49A, opacity: 0.55)
    static let chartFillTop = Color(hex: 0xF0D49A, opacity: 0.20)
    static let chartFillBottom = Color(hex: 0xF0D49A, opacity: 0)
    static let chartLossLine = Color(hex: 0xF28D7C, opacity: 0.55)

    static let orbFace = LinearGradient(colors: [Color(hex: 0xF0D49A), Color(hex: 0xC9A66B)], startPoint: .top, endPoint: .bottom)
    static let orbRim = Color(hex: 0xFFF1CC, opacity: 0.70)
    static let orbTrack = Color(hex: 0x1A1308, opacity: 0.22)
    static let orbFill = Color(hex: 0x1A1308)
    static let tabBarFill = Color(hex: 0x15130F)
}
