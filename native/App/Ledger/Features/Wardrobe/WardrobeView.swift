import SwiftUI
import GameCore
import Simulation

enum WardrobePart: String, CaseIterable, Hashable {
    case you = "You", appLook = "App", businesses = "Businesses", settings = "Settings"
}

@MainActor
final class WardrobeFocus {
    static let shared = WardrobeFocus()
    var part: WardrobePart?
}

struct WardrobeView: View {
    @Environment(GameStore.self) var store
    @Environment(OnlineSession.self) private var online
    @State private var part: WardrobePart = .you
    @State private var businessID: Int?
    @State private var pending: PendingAction?
    @State private var tryOn: TryOnRequest?

    private let forBusiness: Bool

    init(business: Int? = nil) {
        forBusiness = business != nil
        _part = State(initialValue: business == nil ? .you : .businesses)
        _businessID = State(initialValue: business)
    }

    var body: some View {
        Group {
            switch part {
            case .you: WardrobeYouPart(pending: $pending, tryOn: $tryOn)
            case .appLook: WardrobeLookPart(pending: $pending, tryOn: $tryOn)
            case .businesses: WardrobeBusinessPart(initialCompanyID: businessID, pending: $pending)
            case .settings: MBScroll { WardrobeSettingsPart() }
            }
        }
        .transition(.opacity)
        .id(part)
        .animation(MBMotion.fade, value: part)
        .mbScreen(title: "Wardrobe", accent: forBusiness ? MBAccent.brass : PhoneApp.profile.mbAccent, pinned: {
            MBSegmented(selection: $part, items: WardrobePart.allCases, title: { (p: WardrobePart) -> String in p.rawValue }, style: .tabs, label: "Wardrobe parts",
                        identifier: { (p: WardrobePart) -> String in "wardrobe-part-" + p.rawValue.lowercased() })
                .editorTabSize()
                .padding(.horizontal, MB.Space.page)
                .padding(.bottom, MB.Space.s)
        }, trailing: { MBGoldPill(id: "wardrobe") })
        .mbConfirm($pending)
        .cosmeticTryOn($tryOn, onShort: { (_: Int) in StoreFocus.shared.target = "store-gold"; store.openStore() })
        .onAppear {
            if let focus = WardrobeFocus.shared.part { part = focus }
            WardrobeFocus.shared.part = nil
        }
        .onChange(of: LookSync.signature) { _, _ in LookSync.push(online) }
    }
}
