import SwiftUI

enum MBArea: String, CaseIterable, Hashable {
    case home, company, group, finance, store, phone, ventures

    var title: String {
        switch self {
        case .home: return "Home"
        case .company: return "Company"
        case .group: return "Group"
        case .finance: return "Money"
        case .store: return "Store"
        case .phone: return "Phone"
        case .ventures: return "Startups"
        }
    }

    var icon: MBIcon {
        switch self {
        case .home: return .home
        case .company: return .storefront
        case .group: return .group
        case .finance: return .bank
        case .store: return .store
        case .phone: return .phone
        case .ventures: return .rocket
        }
    }

    var accent: MBAccent {
        switch self {
        case .home: return .brass
        case .company: return MBAccent(color: Color(hex: 0xF2A65A), ink: Color(hex: 0x2A1404), light: Color(hex: 0xC8742A))
        case .group: return MBAccent(color: Color(hex: 0x8FD3B0), ink: Color(hex: 0x05221A), light: Color(hex: 0x2E8A64))
        case .finance: return MBAccent(color: Color(hex: 0x6FB8EC), ink: Color(hex: 0x041629), light: Color(hex: 0x1E5E98))
        case .store: return MBAccent(color: Color(hex: 0xD3A8F7), ink: Color(hex: 0x1E0B2E), light: Color(hex: 0x7A3FB0))
        case .phone: return MBAccent(color: Color(hex: 0xC9C4BA), ink: Color(hex: 0x15130F), light: Color(hex: 0x5E5A54))
        case .ventures: return MBAccent(color: Color(hex: 0x7FD6E0), ink: Color(hex: 0x03201F), light: Color(hex: 0x23808A))
        }
    }

    var wash: Color {
        switch self {
        case .home: return .clear
        case .company: return Color(hex: 0x6A3410)
        case .group: return Color(hex: 0x0F4A34)
        case .finance: return Color(hex: 0x0C2F5C)
        case .store: return Color(hex: 0x3E1766)
        case .phone: return Color(hex: 0x2E2C29)
        case .ventures: return Color(hex: 0x0B4247)
        }
    }

    var paperButton: Color { self == .home ? Color(hex: 0x4A3412) : wash }

    var headerWash: Color { wash.opacity(self == .home ? 0 : 0.45) }
}

private struct MBAreaKey: EnvironmentKey { static let defaultValue: MBArea = .home }

extension EnvironmentValues {
    var mbArea: MBArea {
        get { self[MBAreaKey.self] }
        set { self[MBAreaKey.self] = newValue }
    }
}

extension View {
    func mbArea(_ area: MBArea) -> some View { environment(\.mbArea, area) }
}

struct MBAreaWash: View {
    let area: MBArea

    var body: some View {
        LinearGradient(stops: [.init(color: area.wash.opacity(0.45), location: 0),
                               .init(color: area.wash.opacity(0.26), location: 0.45),
                               .init(color: area.wash.opacity(0.14), location: 1)],
                       startPoint: .top, endPoint: .bottom)
            .ignoresSafeArea()
            .allowsHitTesting(false)
    }
}

struct MBAreaHeaderFill: View {
    let area: MBArea

    var body: some View {
        ZStack {
            MB.ground
            area.headerWash
        }
    }
}
