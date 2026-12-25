import SwiftUI
import GameCore
import Countries
import Property
import Production
import Simulation

struct BuildingRebuildPage: View {
    var placeID: String
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online: OnlineSession?
    @State private var server: BuildingServerRead?
    @State private var floors: Int?
    @State private var sending = false
    @State private var pending: PendingAction?

    var body: some View {
        let read: BuildingFloorsRead? = store.engine?.buildingFloors(placeID: placeID)
        MBScroll {
            if let read {
                content(read)
                    .padding(.horizontal, MB.Space.page)
            } else {
                MBEmptyState.nothingYet(title: "You no longer own this building.")
            }
        }
        .mbScreen(title: "Rebuild bigger", subtitle: read?.address ?? "")
        .mbConfirm($pending)
        .accessibilityIdentifier("building-rebuild-page")
        .task {
            await store.followSharedRebuilds()
            server = await store.buildingServer(placeID)
        }
    }

    @ViewBuilder private func content(_ read: BuildingFloorsRead) -> some View {
        if let works = read.works {
            BuildNote(text: "Building \(works.floors) floors. \(read.weeksLeft) weeks left.")
        } else if let option = read.rebuild.first(where: { $0.floors == floors }) ?? read.rebuild.last {
            VStack(alignment: .leading, spacing: MB.Space.m) {
                HStack(spacing: MB.Space.s) {
                    picture(read, floors: read.floors, label: "Now, \(read.floors) \(read.floors == 1 ? "floor" : "floors")")
                    Text("\u{203A}").mbFace(24, 800, MB.brassInk).frame(width: 36, height: 36).background(Circle().fill(MB.brass)).accessibilityHidden(true).dynamicTypeSize(...DynamicTypeSize.xxLarge)
                    picture(read, floors: option.floors, label: "New, \(option.floors) floors")
                }
                MBSegmented(selection: Binding(get: { option.floors }, set: { (n: Int) in floors = n }), items: read.rebuild.map(\.floors),
                            title: { (n: Int) -> String in n == read.rebuild.last?.floors ? "\(n), the limit" : "\(n) floors" }, label: "Floors",
                            identifier: { (n: Int) -> String in "rebuild-floors-\(n)" })
                rows(read, option: option)
                stats(read, option: option)
                button(read, option: option)
            }
        } else {
            BuildNote(text: "This building is as tall as the city allows here.")
        }
    }

    private func picture(_ read: BuildingFloorsRead, floors: Int, label: String) -> some View {
        VStack(spacing: MB.Space.xs) {
            if let art = store.ownBuildingArt(read, floors: floors) { BuildingPicture(art: art, height: 200) }
            Text(label).mbFace(12, 600, MB.inkSoft)
        }
        .frame(maxWidth: .infinity)
    }

    private func tenants(_ read: BuildingFloorsRead) -> Int {
        read.units.filter { (u: FloorUnitRead) -> Bool in
            switch u.holder {
            case .town, .player: return true
            case .company, nil: return false
            }
        }.count
    }

    private func townUnits(_ read: BuildingFloorsRead) -> [FloorUnitRead] {
        read.units.filter { (u: FloorUnitRead) -> Bool in
            if case .town = u.holder { return true }
            return false
        }
    }

    private func playerTenants(_ read: BuildingFloorsRead) -> Int {
        tenants(read) - townUnits(read).count
    }

    private func noticeValue(_ read: BuildingFloorsRead) -> String {
        let town: Bool = !townUnits(read).isEmpty
        let players: Bool = playerTenants(read) > 0
        let weeks: String = "\(FloorRules.noticeWeeks) weeks"
        let days: String = "\(BuildingNoticeRules.playerRealDays) real days"
        if town && players { return "\(weeks), players \(days)" }
        return players ? days : weeks
    }

    private func moveOutLine(_ read: BuildingFloorsRead) -> String {
        if !townUnits(read).isEmpty && playerTenants(read) > 0 {
            return "Town tenants have \(FloorRules.noticeWeeks) weeks to move out. Players have \(BuildingNoticeRules.playerRealDays) real days."
        }
        return "Tenants have \(noticeValue(read)) to move out."
    }

    private func rows(_ read: BuildingFloorsRead, option: RebuildOption) -> some View {
        let count: Int = tenants(read)
        let materials: String = option.materials.sorted { $0.value > $1.value }.prefix(4).map { "\($0.value) \($0.key.rawValue)" }.joined(separator: ", ")
        return VStack(spacing: 0) {
            OwnBuildingRow(title: count == 0 ? "No tenants to tell" : count == 1 ? "Notice to 1 tenant" : "Notice to \(count) tenants",
                           detail: count == 0 ? "Work can start now" : "They move out, then work starts", value: count == 0 ? "" : noticeValue(read), icon: .group, valueMark: playerTenants(read) > 0 ? .real : nil)
            MBHairline()
            OwnBuildingRow(title: "Building time", detail: "20 weeks, plus 5 a floor", value: "\(option.weeks) weeks", icon: .wrench, valueMark: playerTenants(read) > 0 ? .game : nil)
            MBHairline()
            OwnBuildingRow(title: "Knock down and build", detail: materials, value: store.buildingMoney(Double(option.cost)), icon: .tag)
        }
    }

    private func stats(_ read: BuildingFloorsRead, option: RebuildOption) -> some View {
        let added: Int = option.floors - read.floors
        let each: Double = read.units.isEmpty ? 0 : read.units.reduce(0) { $0 + Double($1.fairRent) } / Double(max(read.floors, 1))
        let after: Double = each * Double(option.floors)
        let gain: Double = after - read.monthlyIncome
        let years: Int = gain > 0 ? max(1, Int((Double(option.cost) / (gain * 12)).rounded())) : 0
        return OwnBuildingStats(items: [(store.buildingMoney(after), "rent a month when let, now \(store.buildingMoney(read.monthlyIncome))"),
                                        ("+\(added)", added == 1 ? "floor" : "floors"),
                                        (years > 0 ? "\(years) years" : "Never", "to earn it back")])
    }

    private func button(_ read: BuildingFloorsRead, option: RebuildOption) -> some View {
        let count: Int = tenants(read)
        return Button(count > 0 ? "Give notice" : "Knock down and build") {
            pending = PendingAction(title: count > 0 ? "Give notice" : "Knock down and build", message: count > 0 ? moveOutLine(read) : "",
                                    button: count > 0 ? "Give notice" : "Build for \(store.buildingMoney(Double(option.cost)))", alwaysAsk: true,
                                    amount: count > 0 ? nil : Double(option.cost), currency: store.engine?.homeCurrency, run: { start(option) })
        }
        .buttonStyle(BuildButtonStyle())
        .disabled(sending)
        .accessibilityIdentifier("rebuild-start")
    }

    private func start(_ option: RebuildOption) {
        guard let service = store.buildingService else { return build(option) }
        guard let read = store.engine?.buildingFloors(placeID: placeID) else { return }
        let town: [FloorUnitRead] = townUnits(read)
        let players: Int = playerTenants(read)
        if players == 0 && !town.isEmpty { return build(option) }
        if players == 0, let why = store.engine?.rebuildRefusal(placeID: placeID, floors: option.floors) {
            store.show(why.message, tone: "warn")
            return
        }
        for unit in town {
            _ = store.floorAction { (e: inout GameEngine) -> Result<Void, FloorRefusal> in e.giveFloorNotice(placeID: placeID, level: unit.level, part: unit.part) }
        }
        sending = true
        Task {
            defer { sending = false }
            await online?.shareProgress(from: store.engine, trigger: .weekPlayed)
            do {
                let week: Int = store.engine?.state.week ?? 0
                let answer: BuildingRebuildAnswer = try await service.buildingRebuildStart(place: placeID, floors: option.floors, cost: option.cost, gameWeek: week)
                if answer.noticed != nil {
                    let day: String = answer.noticeAt.map { "on \(RealTimeWords.when(Date(timeIntervalSince1970: $0)))" } ?? "in \(RealTimeWords.days(BuildingNoticeRules.playerRealDays))"
                    store.show("Notice given. The player leaves \(day).", tone: "n")
                } else if let began = answer.startWeek, let need = answer.needWeeks {
                    store.act { (e: inout GameEngine) in
                        _ = e.followSharedRebuild(placeID: placeID, floors: option.floors, readyWeek: began + need, cost: option.cost)
                    }
                    store.show("Work has started. It takes \(need) weeks.", tone: "n")
                    await online?.syncMarketMoney(store: store)
                }
            } catch {
                store.show(OwnBuildingWords.refusal(error), tone: "warn")
            }
            server = await store.buildingServer(placeID)
        }
    }

    private func build(_ option: RebuildOption) {
        let result: Result<RebuildStep, FloorRefusal>? = store.act { (e: inout GameEngine) -> Result<RebuildStep, FloorRefusal> in
            e.rebuildBigger(placeID: placeID, floors: option.floors, charged: true)
        }
        switch result {
        case .failure(let why)?: store.show(why.message, tone: "warn")
        case .success(.noticed(_, let weeks))?: store.show("Notice given. Tenants leave in \(weeks) weeks.", tone: "n")
        case .success(.started(let weeks))?: store.show("Work has started. It takes \(weeks) weeks.", tone: "n")
        case nil: break
        }
    }
}
