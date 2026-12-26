import SwiftUI
import GameCore
import Businesses
import Simulation

enum BoxPrizeChoice: Equatable {
    case equip
    case useOnCompany
    case keptOnly

    @MainActor static func of(_ use: RewardUse, companies: Int) -> BoxPrizeChoice {
        switch use {
        case .wear(let r): return r.fitsPlayerCard ? .equip : companies > 0 ? .useOnCompany : .keptOnly
        case .character, .profileCard: return .equip
        case .companyCard: return companies > 0 ? .useOnCompany : .keptOnly
        case .kept, .later: return .keptOnly
        }
    }
}

struct BoxPrizeBar: View {
    var item: Unlockable
    var piece: ArtifactItem?
    var desk: PieceDesk
    var sellLook: String? = nil
    var leave: () -> Void = {}
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online
    @Environment(\.rewardPlaceOpener) private var opener
    @ObservedObject private var season = SeasonModel.shared
    @ObservedObject private var local = ProfileLocal.shared
    private let session = StoreSession.shared
    @State private var kept = false
    @State private var choosing = false
    @State private var placed: String?
    @State private var pending: PendingAction?

    private static let swap: AnyTransition = .asymmetric(insertion: .opacity, removal: .identity)

    private var companies: [Company] { store.engine?.state.companies.filter { (c: Company) -> Bool in c.status.isLive } ?? [] }

    var body: some View {
        let use: RewardUse = RewardUse.of(item)
        let choice: BoxPrizeChoice = BoxPrizeChoice.of(use, companies: companies.count)
        VStack(spacing: MB.Space.s) {
            if let placed {
                MBStatusPill(text: placed, state: .ok).transition(Self.swap)
            } else if worn(use) {
                MBStatusPill(text: "Equipped", state: .ok).transition(Self.swap)
            } else if choosing {
                companyList(use).transition(Self.swap)
            } else if kept || choice == .keptOnly {
                keptLine(use).transition(Self.swap)
            } else {
                VStack(spacing: MB.Space.s) {
                    Button { equip(use, choice) } label: { Text(equipTitle(use, choice)).lineLimit(2).minimumScaleFactor(0.8) }
                        .buttonStyle(MBStoreGoldButtonStyle(wide: true))
                        .accessibilityIdentifier("box-equip")
                    HStack(spacing: MB.Space.s) {
                        Button("Keep it") { MBHaptics.play(.tick); kept = true }
                            .buttonStyle(MBStoreQuietButtonStyle(wide: true))
                            .accessibilityIdentifier("box-keep")
                        if let sellLook { LookSellLink(look: sellLook, title: "Sell or auction", close: leave) }
                    }
                }
                .transition(Self.swap)
            }
            if let piece { PieceActions(item: piece, desk: desk) }
        }
        .frame(maxWidth: 350)
        .animation(MBMotion.enter, value: kept)
        .animation(MBMotion.enter, value: choosing)
        .mbConfirm($pending)
    }

    private func equipTitle(_ use: RewardUse, _ choice: BoxPrizeChoice) -> String {
        guard choice == .equip else { return "Use on a company" }
        if case .character = use { return "Wear it now" }
        return "Use it now"
    }

    private func worn(_ use: RewardUse) -> Bool {
        switch use {
        case .wear(let r): return r.fitsPlayerCard && season.pass.equipped[r.kind.rawValue] == r.id
        case .character(_, let look): return look == local.avatar
        case .profileCard(let i): return season.pass.equipped[SeasonPass.profileCardKey] == i.id
        case .companyCard, .kept, .later: return false
        }
    }

    @ViewBuilder private func keptLine(_ use: RewardUse) -> some View {
        let line: (text: String, place: RewardPlace?) = Self.keptText(use, companies: companies.count)
        HStack(spacing: MB.Space.s) {
            Text(line.text).mbText(.caption, color: MB.gain).multilineTextAlignment(.center).lineLimit(2)
            if let place = line.place, let opener {
                Button { MBHaptics.play(.tick); opener(place) } label: { Text("Show me").mbText(.caption, color: MB.inkSoft).fontWeight(.semibold).frame(minHeight: 30).padding(.vertical, MB.Space.s).contentShape(Rectangle()).padding(.vertical, -MB.Space.s) }
                    .buttonStyle(MBPressStyle())
                    .accessibilityIdentifier("reward-show-me")
            }
        }
    }

    private static func keptForCompanies(_ companies: Int) -> (text: String, place: RewardPlace?) {
        companies > 0 ? ("Kept for your companies.", .company) : ("Kept. Start a company to use it.", nil)
    }

    static func keptText(_ use: RewardUse, companies: Int) -> (text: String, place: RewardPlace?) {
        switch use {
        case .wear(let r): return r.fitsPlayerCard ? ("Kept in your wardrobe.", .wardrobe) : keptForCompanies(companies)
        case .character: return ("Kept in your wardrobe.", .wardrobe)
        case .profileCard: return ("Kept in your wardrobe.", .wardrobe)
        case .companyCard: return keptForCompanies(companies)
        case .kept(let text, let place): return (text, place)
        case .later(let text): return (text, nil)
        }
    }

    private func companyList(_ use: RewardUse) -> some View {
        VStack(spacing: MB.Space.xs) {
            Text("Which company?").mbText(.caption)
            ScrollView(.horizontal) {
                HStack(spacing: MB.Space.s) {
                    ForEach(companies) { (c: Company) in
                        MBChip(title: c.name) { apply(use, to: c) }
                    }
                    Button { choosing = false } label: { Text("Cancel").mbText(.caption, color: MB.inkSoft).frame(minHeight: 40) }
                        .buttonStyle(MBPressStyle())
                }
            }
            .scrollIndicators(.hidden)
        }
    }

    private func equip(_ use: RewardUse, _ choice: BoxPrizeChoice) {
        MBHaptics.play(.tick)
        if choice == .useOnCompany {
            let list: [Company] = companies
            if list.count == 1, let only = list.first { apply(use, to: only) } else { choosing = true }
            return
        }
        switch use {
        case .wear(let r):
            _ = season.equip(r.id)
            done(r.title + " is equipped.")
        case .character(let r, let look):
            local.setAvatar(look)
            done(r.title + " is on your character.")
        case .profileCard(let i):
            season.unequip(.backdrop)
            _ = season.equipProfileCard(i.id)
            done(item.title + " is on your player card.")
        case .companyCard, .kept, .later:
            break
        }
    }

    private func apply(_ use: RewardUse, to c: Company) {
        choosing = false
        let companyID: Int = c.id
        switch use {
        case .wear(let r):
            let id: String = r.id
            _ = store.act { (e: inout GameEngine) -> Void in _ = e.setCompanyBackdrop(companyID: companyID, id: id) }
        case .companyCard(let i):
            let cabinet: Cabinet = session.state.cabinet
            let id: String = i.id
            _ = store.act { (e: inout GameEngine) -> Void in _ = e.applyCompanyCard(itemID: id, companyID: companyID, cabinet: cabinet) }
        default:
            return
        }
        placed = "On " + c.name
        done(item.title + " is on " + c.name + ".")
    }

    private func done(_ text: String) {
        LookSync.push(online)
        store.tell("", text, tone: "good")
    }
}
