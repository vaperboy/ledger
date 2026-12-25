import SwiftUI
import GameCore
import Countries
import Property
import Simulation

struct BuildingFloorsPage: View {
    var placeID: String
    @Environment(GameStore.self) private var store
    @State private var server: BuildingServerRead?

    var body: some View {
        let read: BuildingFloorsRead? = store.engine?.buildingFloors(placeID: placeID)
        MBScroll {
            if let read {
                VStack(alignment: .leading, spacing: MB.Space.l) {
                    crossSection(read)
                    if let works = read.works {
                        Text("Building \(works.floors) floors. \(read.weeksLeft) weeks left.").mbFace(13, 700, MB.ink)
                            .accessibilityIdentifier("building-works")
                    }
                    BuildingJobRow(placeID: placeID)
                    footer(read)
                }
                .padding(.horizontal, MB.Space.page)
            } else {
                MBEmptyState.nothingYet(title: "You no longer own this building.")
            }
        }
        .mbScreen(title: read?.address ?? "Building", subtitle: "Yours")
        .accessibilityIdentifier("building-floors")
        .task(id: placeID) { server = await store.buildingServer(placeID) }
    }

    private func crossSection(_ read: BuildingFloorsRead) -> some View {
        let room: Int = read.rebuild.last.map { $0.floors - read.floors } ?? 0
        let cap: Int = read.rebuild.last?.floors ?? read.floors
        return HStack(alignment: .top, spacing: MB.Space.m) {
            if let art = store.ownBuildingArt(read, floors: read.floors) {
                BuildingPicture(art: art, height: 340)
            }
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                if room > 0 {
                    VStack(alignment: .leading, spacing: MB.Space.xxs) {
                        Text("+ \(room) floors allowed").mbFace(12, 700, MB.ink)
                        Text("Limit here is \(cap)").mbFace(11, 600, MB.inkSoft)
                    }
                    .padding(MB.Space.s)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .mbCard()
                }
                ForEach(read.units.reversed()) { (unit: FloorUnitRead) in chip(unit, read: read) }
            }
            .frame(maxWidth: .infinity)
        }
    }

    private func chip(_ unit: FloorUnitRead, read: BuildingFloorsRead) -> some View {
        let divided: Bool = read.divided.contains(unit.level)
        let offer: BuildingServerUnit? = server?.units.first { $0.level == unit.level && $0.part == unit.part }
        let name: String
        let line: String
        switch unit.holder {
        case .town:
            name = "\(OwnBuildingWords.use(unit.use)), town tenant"
            line = "\(store.buildingMoney(unit.monthlyIncome)) a month"
        case .company:
            name = unit.companyName ?? OwnBuildingWords.use(unit.use)
            line = "\(store.buildingMoney(unit.monthlyIncome)) a month"
        case .player:
            name = offer?.tenant ?? "Player tenant"
            line = "\(store.buildingMoney(unit.monthlyIncome)) a month"
        case nil:
            name = "\(OwnBuildingWords.unit(unit, divided: divided)): empty"
            line = offer?.askRent.map { "Offered at \(store.buildingMoney(Double($0)))" } ?? unit.emptyWeeks.map { "0, \($0 * 7) days" } ?? "No rent"
        }
        return Button {
            store.push(.ownBuilding(placeID, .floor(level: unit.level, part: unit.part)))
        } label: {
            VStack(alignment: .leading, spacing: 0) {
                Text(name).mbFace(12, 700, MB.ink).lineLimit(1).minimumScaleFactor(0.7)
                Text(line).mbFace(11, 600, unit.holder == nil ? MB.loss : MB.inkSoft).lineLimit(1).minimumScaleFactor(0.7)
            }
            .padding(.horizontal, MB.Space.s)
            .frame(maxWidth: .infinity, minHeight: MB.Space.touch, alignment: .leading)
            .mbCard()
            .overlay(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous).strokeBorder(MB.brass, lineWidth: unit.holder == nil ? MB.Stroke.rim : 0))
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityIdentifier("building-floor-\(unit.id)")
    }

    private func footer(_ read: BuildingFloorsRead) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            HStack(alignment: .lastTextBaseline) {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Rent coming in").mbFace(13, 500, MB.inkSoft)
                    Text(store.buildingMoney(read.monthlyIncome)).mbFace(38, 400, MB.ink, .figure).lineLimit(1).minimumScaleFactor(0.6)
                }
                Spacer(minLength: MB.Space.s)
                VStack(alignment: .trailing, spacing: 0) {
                    Text("a month").mbFace(13, 500, MB.ink)
                    Text("Tap a floor").mbFace(13, 500, MB.inkSoft)
                }
            }
            HStack(spacing: MB.Space.s) {
                Button("Change style") { store.push(.ownBuilding(placeID, .style)) }
                    .buttonStyle(BuildButtonStyle(kind: .outline))
                    .accessibilityIdentifier("building-change-style")
                Button("Rebuild bigger") { store.push(.ownBuilding(placeID, .rebuild)) }
                    .buttonStyle(BuildButtonStyle())
                    .accessibilityIdentifier("building-rebuild")
            }
        }
    }
}
