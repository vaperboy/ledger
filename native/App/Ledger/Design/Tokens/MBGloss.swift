import SwiftUI

extension MB {
    static let glassPanelBase = Color(hex: 0x141312)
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
