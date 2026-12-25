import SwiftUI
import GameCore
import Countries
import Property
import OnlineLogic
import Simulation

enum CityGiftLook {
    static func title(_ gift: String) -> String { gift.capitalized }

    static func picture(_ gift: String) -> String? {
        switch gift {
        case "flowers": return "bouquet"
        case "cake": return "celebration_cake"
        case "plant": return "potted_plant"
        default: return nil
        }
    }

    static func icon(_ gift: String) -> MBIcon {
        switch gift {
        case "flowers": return .sun
        case "balloons": return .star
        case "cake": return .gift
        default: return .crest
        }
    }
}

struct CityPartyCard: View {
    var town: CityKey
    var opening: CityOpeningNear
    var close: () -> Void
    var short = false
    @State private var others = false
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online: OnlineSession?
    @State private var chosen = "flowers"
    @State private var sending = false
    @State private var problem: String?

    private var prices: [CityPartyRead.Price] { CityNeighbours.shared.parties[town]?.gifts ?? [] }
    private var price: Double? { prices.first { $0.gift == chosen }?.price }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            HStack(alignment: .top) {
                if let trade = opening.trade { CityServiceTradeArt(trade: trade) }
                VStack(alignment: .leading, spacing: 0) {
                    Text(short ? "\(opening.company) has opened" : "\(opening.company) opened near you").mbFace(17, 800, MB.ink, .title).lineLimit(2)
                    Text(short ? "\(opening.address). Say hello." : detail).mbFace(12, 500, MB.inkSoft).lineLimit(2)
                }
                Spacer(minLength: MB.Space.s)
                Button(action: close) {
                    MBIconView(.close, size: MB.Icon.m, color: MB.ink)
                        .frame(width: MB.Space.touch, height: MB.Space.touch)
                        .contentShape(Rectangle())
                }
                .buttonStyle(MBPressStyle())
                .accessibilityLabel("Close")
                .accessibilityIdentifier("city-party-close")
            }
            if opening.gift == nil {
                if !short || others {
                    HStack(spacing: MB.Space.s) {
                        ForEach(prices) { (p: CityPartyRead.Price) in tile(p) }
                    }
                }
                CityMapWideButton(title: "Send \(chosen), \(money(price ?? 0))", identifier: "city-party-send") { send() }
                    .disabled(sending || price == nil)
            } else {
                BuildNote(text: "You sent \(opening.gift ?? "a gift").")
            }
            if !opening.visited {
                CityMapWideButton(title: "Just visit, free", main: false, identifier: "city-party-visit") { visit() }
                    .disabled(sending)
            }
            if short && opening.gift == nil && !others {
                Button("Other gifts") {
                    MBHaptics.play(.tick)
                    others = true
                }
                .buttonStyle(MBPressStyle())
                .mbFace(14, 800, CityMapGlass.sign)
                .frame(maxWidth: .infinity, minHeight: MB.Space.touch)
                .accessibilityIdentifier("city-party-others")
            }
            if let problem { BuildNote(text: problem) }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("city-party")
    }

    private var detail: String {
        let left: String = opening.endsAt.map { "The party lasts \(RealTimeWords.days(CityNeighbourWords.daysLeft($0))) more." } ?? ""
        return [opening.owner.map { $0 + "." }, left].compactMap { $0 }.joined(separator: " ")
    }

    private func money(_ value: Double) -> String { store.engine?.homeCurrency.amount(value) ?? "" }

    private func tile(_ p: CityPartyRead.Price) -> some View {
        Button {
            MBHaptics.play(.tick)
            chosen = p.gift
        } label: {
            VStack(spacing: MB.Space.xxs) {
                if let cell = CityGiftLook.picture(p.gift) {
                    MBArt(.cell(sheet: "products", cell: cell), contentMode: .fit).frame(height: 40).accessibilityHidden(true)
                } else {
                    MBIconView(CityGiftLook.icon(p.gift), size: MB.Icon.l, color: MB.brass).frame(height: 40)
                }
                Text(CityGiftLook.title(p.gift)).mbFace(12, 800, MB.ink).lineLimit(1).minimumScaleFactor(0.7)
                Text(money(p.price)).mbFace(11, 600, MB.inkSoft).lineLimit(1).minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity, minHeight: MB.Space.touch)
            .padding(.vertical, MB.Space.s)
            .background(RoundedRectangle(cornerRadius: MB.Radius.control, style: .continuous).strokeBorder(chosen == p.gift ? MB.gain : MB.hairStrong, lineWidth: chosen == p.gift ? 2 : 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityAddTraits(chosen == p.gift ? .isSelected : [])
        .accessibilityIdentifier("city-gift-\(p.gift)")
    }

    private func visit() {
        guard let online else { return }
        sending = true
        Task {
            do {
                try await online.service.cityPartyVisit(placeID: opening.placeID)
                await CityNeighbours.shared.loadParties(town, service: online.service)
                MBHaptics.play(.outcomeGood)
                store.push(.cityPlace(countryCode: town.countryCode, cityID: town.cityID, placeID: opening.placeID))
            } catch {
                problem = CityNeighbourWords.refusal(error)
            }
            sending = false
        }
    }

    private func send() {
        guard let online else { return }
        sending = true
        let gift = chosen
        Task {
            do {
                _ = try await OnlineBackend.shared.runOnce(key: RequestKey.make(), op: "party_gift", args: ["place": .string(opening.placeID), "gift": .string(gift)], device: DeviceIdentity.current)
                await online.bookSettlements(store: store)
                await CityNeighbours.shared.loadParties(town, service: online.service)
                MBHaptics.play(.outcomeGood)
                store.show("Gift sent to \(opening.company)")
                close()
            } catch {
                problem = CityNeighbourWords.refusal(error)
                MBHaptics.play(.refuse)
            }
            sending = false
        }
    }
}

struct CityPartyScreen: View {
    var town: CityKey
    var placeID: String
    @Environment(OnlineSession.self) private var online: OnlineSession?
    @Environment(\.dismiss) private var dismiss
    @State private var loaded = false

    var body: some View {
        MBScroll {
            VStack(alignment: .leading, spacing: MB.Space.m) {
                if let opening = CityNeighbours.shared.party(town, placeID: placeID) {
                    CityPartyCard(town: town, opening: opening) { dismiss() }
                } else if loaded {
                    MBEmptyState.nothingYet(title: "There is no opening party here now.")
                } else {
                    BuildNote(text: "Looking for the party.")
                }
            }
            .padding(.horizontal, MB.Space.page)
        }
        .mbScreen(title: "Opening party")
        .task {
            if let online { await CityNeighbours.shared.loadParties(town, service: online.service) }
            loaded = true
        }
        .accessibilityIdentifier("city-party-page")
    }
}
