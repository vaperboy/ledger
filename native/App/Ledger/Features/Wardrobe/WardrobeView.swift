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
    @State private var pending: PendingAction?
    @State private var tryOn: TryOnRequest?
    @State private var shortOfGold = false
    @State private var shortNeed = 0

    var body: some View {
        VStack(spacing: 0) {
            switch part {
            case .you: WardrobeYouPart(pending: $pending, tryOn: $tryOn)
            case .appLook: WardrobeLookPart(pending: $pending, tryOn: $tryOn)
            case .businesses: WardrobeBusinessPart()
            case .settings: MBScroll { WardrobeSettingsPart() }
            }
        }
        .mbSectionSlide(part, in: WardrobePart.allCases)
        .mbScreen(title: "Change your look", accent: PhoneApp.profile.mbAccent, pinned: {
            MBSegmented(selection: $part, items: WardrobePart.allCases, title: { (p: WardrobePart) -> String in p.rawValue }, style: .tabs, label: "Wardrobe parts",
                        identifier: { (p: WardrobePart) -> String in "wardrobe-part-" + p.rawValue.lowercased() })
                .editorTabSize()
                .padding(.horizontal, MB.Space.page)
                .padding(.bottom, MB.Space.s)
        }, trailing: { MBGoldPill(id: "wardrobe") })
        .mbConfirm($pending)
        .cosmeticTryOn($tryOn, onShort: { (price: Int) in shortNeed = price; shortOfGold = true })
        .mbSheet(isPresented: $shortOfGold, title: "Not enough gold", detent: .page) {
            ShortOfGoldCard(needed: shortNeed, onPacks: { shortOfGold = false; StorePurchase.afterPopup { store.openStoreGold() } })
        }
        .onAppear {
            if let focus = WardrobeFocus.shared.part { part = focus }
            WardrobeFocus.shared.part = nil
        }
        .onChange(of: LookSync.signature) { _, _ in LookSync.push(online) }
    }
}
