import SwiftUI
import GameCore
import Businesses
import Countries
import Property
import Simulation

private enum FloorPick: Hashable {
    case own(Int)
    case stay
    case empty
}

private enum FloorStayTo: String, CaseIterable, Hashable {
    case players = "Players"
    case town = "Town tenant"
}

struct BuildingFloorPage: View {
    var placeID: String
    var level: Int
    var part: Int
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online: OnlineSession?
    @State private var server: BuildingServerRead?
    @State private var pick: FloorPick = .stay
    @State private var to: FloorStayTo = .players
    @State private var percent = 100.0
    @State private var sending = false
    @State private var pending: PendingAction?

    var body: some View {
        let read: BuildingFloorsRead? = store.engine?.buildingFloors(placeID: placeID)
        let unit: FloorUnitRead? = read?.units.first { $0.level == level && $0.part == part }
        MBScroll {
            if let read, let unit {
                VStack(alignment: .leading, spacing: MB.Space.m) {
                    MBArt(.file(premisesPicture(unit.use)))
                        .frame(maxWidth: .infinity)
                        .frame(height: 130)
                        .clipShape(RoundedRectangle(cornerRadius: MB.Radius.stage, style: .continuous))
                        .accessibilityHidden(true)
                    header(unit)
                    if unit.holder == nil { empty(unit, read: read) } else { held(unit, read: read) }
                    if level == 0 {
                        Button("Divide or join next door") { store.push(.ownBuilding(placeID, .shop)) }
                            .buttonStyle(BuildButtonStyle(kind: .outline))
                            .accessibilityIdentifier("floor-divide-join")
                    }
                }
                .padding(.horizontal, MB.Space.page)
            } else {
                MBEmptyState.nothingYet(title: "This floor is not here any more.")
            }
        }
        .mbScreen(title: OwnBuildingWords.floor(level), subtitle: read?.address ?? "")
        .mbConfirm($pending)
        .accessibilityIdentifier("building-floor")
        .task { server = await store.buildingServer(placeID) }
    }

    private func premisesPicture(_ use: FloorUse) -> String {
        switch use {
        case .shop: return "premises.shop-medium.1"
        case .office: return "premises.office-large.1"
        default: return "premises.hotel-large.1"
        }
    }

    private var listed: BuildingServerUnit? { server?.units.first { $0.level == level && $0.part == part } }

    private func header(_ unit: FloorUnitRead) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            Text(unit.holder == nil ? "\(OwnBuildingWords.floor(level)) is empty" : "\(OwnBuildingWords.floor(level)) is let").mbFace(22, 800, MB.ink, .title)
            Text("\(unit.squareMetres) m\u{00B2} of \(OwnBuildingWords.space(unit.use)).\(unit.emptyWeeks.map { " Empty for \($0 * 7) days." } ?? "")")
                .mbFace(13, 500, MB.inkSoft)
        }
    }

    private func companies(_ read: BuildingFloorsRead) -> [Company] {
        let used: Int? = store.engine?.state.holdings.record(read.ref)?.usedBy
        return (store.engine?.state.companies ?? []).filter { (c: Company) -> Bool in c.status.isLive && (used == nil || used == c.id) }
    }

    @ViewBuilder private func empty(_ unit: FloorUnitRead, read: BuildingFloorsRead) -> some View {
        if unit.allowedUses.count > 1 {
            MBSegmented(selection: Binding(get: { unit.use }, set: { (use: FloorUse) in
                _ = store.floorAction { (e: inout GameEngine) -> Result<Void, FloorRefusal> in e.setFloorUse(placeID: placeID, level: level, part: part, use: use) }
            }), items: unit.allowedUses, title: { (u: FloorUse) -> String in OwnBuildingWords.use(u) }, label: "Use of the floor",
                        identifier: { (u: FloorUse) -> String in "floor-use-" + u.rawValue })
        }
        let own: Double = Double(unit.fairRent * FloorRules.companyPercent / 100)
        ForEach(companies(read)) { (c: Company) in
            OwnBuildingChoice(title: "Use it yourself", detail: "\(c.name) moves in and pays your building \(store.buildingMoney(own)) a month", selected: pick == .own(c.id)) { pick = .own(c.id) }
                .accessibilityIdentifier("floor-own-\(c.id)")
        }
        OwnBuildingChoice(title: "Let it through AirStay", detail: "\(OwnBuildingWords.use(unit.use)) space here goes for about \(store.buildingMoney(Double(unit.fairRent)))", selected: pick == .stay) { pick = .stay }
            .accessibilityIdentifier("floor-stay")
        if pick == .stay { stayTerms(unit) }
        OwnBuildingChoice(title: "Leave it empty", detail: read.units.contains(where: { $0.holder != nil }) && unit.upkeep > 0 ? "No rent. Upkeep \(store.buildingMoney(Double(unit.upkeep))) a month." : "No rent.", selected: pick == .empty) { pick = .empty }
            .accessibilityIdentifier("floor-empty")
        if unit.level == 0 && read.closedWeeks > 0 { BuildNote(text: "Closed for works for \(read.closedWeeks) more \(read.closedWeeks == 1 ? "week" : "weeks").") }
        action(unit, read: read, own: own)
            .disabled(unit.level == 0 && read.closedWeeks > 0)
    }

    private func asked(_ unit: FloorUnitRead) -> Int {
        min(max(Int(Double(unit.fairRent) * percent / 100), unit.rentRange.lowerBound), unit.rentRange.upperBound)
    }

    @ViewBuilder private func stayTerms(_ unit: FloorUnitRead) -> some View {
        MBSegmented(selection: $to, items: FloorStayTo.allCases, title: { (t: FloorStayTo) -> String in t.rawValue }, label: "Who can rent it",
                    identifier: { (t: FloorStayTo) -> String in "floor-to-" + (t == .players ? "players" : "town") })
        let rent: Int = asked(unit)
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
                Text(store.buildingMoney(Double(rent))).mbFace(40, 800, MB.ink, .figure).lineLimit(1).minimumScaleFactor(0.5)
                Text("a month").mbFace(17, 700, MB.inkSoft)
            }
            .accessibilityElement(children: .combine)
            Text(PlaceDealWords.against(each: Double(rent), market: Double(unit.fairRent), money: store.buildingMoney(Double(unit.fairRent))))
                .mbFace(15, 500, MB.inkSoft).fixedSize(horizontal: false, vertical: true)
        }
        VStack(spacing: MB.Space.xs) {
            MarketMarkButton(atMarket: percent == 100, share: 0.5, identifier: "floor-rent-market") { percent = 100 }
            MBSlider(value: $percent, range: 50...150, step: 5, label: "Rent a month")
                .accessibilityValue(store.buildingMoney(Double(rent)))
                .accessibilityIdentifier("floor-rent")
            PriceRangeEnds(low: store.buildingMoney(Double(unit.rentRange.lowerBound)), high: store.buildingMoney(Double(unit.rentRange.upperBound)))
        }
        if to == .town { townOutlook(rent: rent, fair: unit.fairRent) }
        if let offer = listed?.askRent {
            OwnBuildingRow(title: "Offered to players", value: store.buildingMoney(Double(offer)))
            Button("Take the offer down") { offerToPlayers(nil) }
                .buttonStyle(BuildButtonStyle(kind: .outline))
                .disabled(sending)
                .accessibilityIdentifier("floor-offer-down")
        }
    }

    private func townOutlook(rent: Int, fair: Int) -> some View {
        let share: Double = FloorRules.occupancyTarget(rent: Double(rent), fair: Double(fair))
        let tint: Color = share >= 0.9 ? MB.gain : share >= 0.5 ? MB.caution : MB.loss
        return VStack(alignment: .leading, spacing: MB.Space.xxs) {
            Text("A town tenant moves in at once").mbText(.name, color: tint)
            Text("and pays about \(Figures.percent(share, decimals: 0)) of the time, \(store.buildingMoney(Double(rent) * share)) a month").mbText(.caption, color: tint)
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbWell()
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("rent-outlook")
    }

    @ViewBuilder private func action(_ unit: FloorUnitRead, read: BuildingFloorsRead, own: Double) -> some View {
        switch pick {
        case .own(let id):
            if let company = store.engine?.state.company(id) {
                let premises = store.engine?.state.premises(ofBusiness: id)
                let paid: Double = premises.map { $0.owned ? 0 : $0.monthlyRent } ?? 0
                if paid > 0 {
                    OwnBuildingStats(items: [(store.buildingMoney(paid), "\(company.name) pays elsewhere now"), (store.buildingMoney(paid - own), "you save each month"), ("1 week", "to move")])
                }
                Button("Move \(company.name) in") {
                    pending = PendingAction(title: "Move \(company.name) in", message: paid > 0 ? "It leaves the place it rents now." : "", button: "Move in", alwaysAsk: paid > 0,
                                            run: { if store.floorAction({ (e: inout GameEngine) -> Result<Void, FloorRefusal> in e.moveCompanyToFloor(placeID: placeID, level: level, part: part, companyID: id) }) { pick = .stay } })
                }
                .buttonStyle(BuildButtonStyle())
                .accessibilityIdentifier("floor-move-in")
            }
        case .stay:
            Button(to == .players ? "Offer it on AirStay" : "Let it to a town tenant") {
                if to == .players { offerToPlayers(asked(unit)) } else { letToTown(asked(unit)) }
            }
            .buttonStyle(BuildButtonStyle())
            .disabled(sending)
            .accessibilityIdentifier("floor-let")
        case .empty:
            Button("Leave it empty") {
                if listed?.askRent != nil { offerToPlayers(nil) }
            }
            .buttonStyle(BuildButtonStyle())
            .accessibilityIdentifier("floor-leave-empty")
        }
    }

    private func letToTown(_ rent: Int) {
        _ = store.floorAction { (e: inout GameEngine) -> Result<Void, FloorRefusal> in e.letFloorToTown(placeID: placeID, level: level, part: part, rent: Double(rent)) }
    }

    private func offerToPlayers(_ rent: Int?) {
        guard let service = store.buildingService else { return store.show("Letting to players needs a connection.", tone: "warn") }
        sending = true
        Task {
            defer { sending = false }
            do {
                try await service.buildingOffer(place: placeID, level: level, part: part, rent: rent)
            } catch {
                store.show(OwnBuildingWords.refusal(error), tone: "warn")
            }
            server = await store.buildingServer(placeID)
        }
    }

    @ViewBuilder private func held(_ unit: FloorUnitRead, read: BuildingFloorsRead) -> some View {
        switch unit.holder {
        case .town(let rent):
            OwnBuildingRow(title: "Town tenant", detail: unit.noticeWeeks.map { "Moves out in \($0) weeks" } ?? "", value: store.buildingMoney(rent))
            if unit.noticeWeeks == nil {
                Button("Give 8 weeks notice") {
                    _ = store.floorAction { (e: inout GameEngine) -> Result<Void, FloorRefusal> in e.giveFloorNotice(placeID: placeID, level: level, part: part) }
                }
                .buttonStyle(BuildButtonStyle(kind: .outline))
                .accessibilityIdentifier("floor-notice")
            }
        case .company(_, let rent):
            OwnBuildingRow(title: unit.companyName ?? "Your business", detail: unit.movingWeeks.map { $0 == 1 ? "Moves in next week" : "Moves in in \($0) weeks" } ?? "Pays your building", value: store.buildingMoney(rent))
            Button("Move it out") {
                _ = store.floorAction { (e: inout GameEngine) -> Result<Void, FloorRefusal> in e.clearFloor(placeID: placeID, level: level, part: part) }
            }
            .buttonStyle(BuildButtonStyle(kind: .outline))
            .accessibilityIdentifier("floor-move-out")
        case .player(let rent):
            OwnBuildingRow(title: listed?.tenant ?? "Player tenant", detail: (listed?.missed ?? 0) > 0 ? "Missed months: \(listed?.missed ?? 0) of \(server?.missedLimit ?? 3)" : "Paid when their game reaches month end", value: store.buildingMoney(rent))
            if let paid = listed?.paidAt {
                RealTimeLabel("Rent last arrived, or they moved in, \(RealTimeWords.when(Date(timeIntervalSince1970: paid))).", identifier: "floor-paid")
            }
            if listed?.noticeAt == nil || listed?.unpaid == true {
                Button(listed?.unpaid == true ? "Remove, no rent for 30 real days" : "Give notice, 8 real days") { end() }
                    .buttonStyle(BuildButtonStyle(kind: .outline))
                    .disabled(sending)
                    .accessibilityIdentifier("floor-notice")
            } else if let leaving = listed?.noticeAt {
                RealTimeLabel("Notice given. They leave \(RealTimeWords.when(Date(timeIntervalSince1970: leaving))).", identifier: "floor-leaving")
            }
        case nil:
            EmptyView()
        }
    }

    private func end() {
        guard let service = store.buildingService else { return }
        sending = true
        Task {
            defer { sending = false }
            do { try await service.buildingEnd(place: placeID, level: level, part: part) } catch { store.show(OwnBuildingWords.refusal(error), tone: "warn") }
            server = await store.buildingServer(placeID)
        }
    }
}
