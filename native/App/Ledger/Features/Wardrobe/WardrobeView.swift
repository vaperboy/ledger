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
    var youTab: WardrobeTab?
    var lookTab: AppLookTab?
    var pickedID: String?

    func show(_ reward: SeasonReward?) {
        clear()
        guard let reward else { return }
        switch reward.kind {
        case .bankCard: part = .appLook; lookTab = .card
        case .screenBackground: part = .appLook; lookTab = .background
        case .backdrop where !reward.fitsPlayerCard: part = .businesses
        case .backdrop, .profileCard: part = .you; youTab = .backdrop
        case .richListFlair: part = .you; youTab = .flair
        case .outfit: part = .you; youTab = .outfit
        case .hair: part = .you; youTab = .hair
        case .face, .skin: part = .you; youTab = .face
        case .companyCard, .buildingStyle: part = .businesses
        default: return
        }
        pickedID = reward.id
    }

    func clear() {
        part = nil
        youTab = nil
        lookTab = nil
        pickedID = nil
    }
}

struct WardrobeView: View {
    @Environment(GameStore.self) var store
    @Environment(OnlineSession.self) private var online
    @State private var part: WardrobePart = WardrobeFocus.shared.part ?? .you
    @State private var youTab: WardrobeTab = WardrobeFocus.shared.youTab ?? .outfit
    @State private var lookTab: AppLookTab = WardrobeFocus.shared.lookTab ?? .background
    @State private var wanted: String? = WardrobeFocus.shared.pickedID
    @State private var companyID: Int?
    @State private var pending: PendingAction?
    @State private var tryOn: TryOnRequest?
    @State private var shortOfGold = false
    @State private var shortNeed = 0

    var body: some View {
        VStack(spacing: 0) {
            switch part {
            case .you: WardrobeYouPart(pending: $pending, tryOn: $tryOn, tab: $youTab, wanted: $wanted)
            case .appLook: WardrobeLookPart(pending: $pending, tryOn: $tryOn, tab: $lookTab, wanted: $wanted)
            case .businesses: WardrobeBusinessPart(companyID: $companyID)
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
            let focus = WardrobeFocus.shared
            if let asked = focus.part { part = asked }
            if let asked = focus.youTab { youTab = asked }
            if let asked = focus.lookTab { lookTab = asked }
            if let asked = focus.pickedID { wanted = asked }
            focus.clear()
        }
        .onChange(of: LookSync.signature) { _, _ in LookSync.push(online) }
    }
}
