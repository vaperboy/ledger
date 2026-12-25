import SwiftUI
import GameCore
import Countries
import Simulation

struct CitiesPage: View {
    var chosen: String
    var founding = false
    var settle = false
    var extra: [BuildCityChoice] = []
    var rents: [CityChoice] = []
    var pick: (String) -> Void
    @Environment(GameStore.self) private var store
    @Environment(\.popupClose) private var popupClose
    @State private var selected: String?
    @State private var showsLater = false

    private var rows: [CityTownRow] {
        let facts: [CityTownFact] = store.memo("cities.facts.\(CityTowns.shared.revision).\(CityShared.shared.revision)") { (e: GameEngine) -> [CityTownFact] in e.cityTownFacts() } ?? []
        let home: String = store.engine?.state.homeCountryCode ?? ""
        return CityTownRow.rows(facts, reads: CityTowns.shared.reads).filter { $0.countryCode == home || $0.mine }
    }

    var body: some View {
        let plan = CityTownsPlan(rows)
        let current: String = selected ?? (plan.open.contains { $0.id == chosen } ? chosen : plan.open.first?.id ?? "")
        VStack(alignment: .leading, spacing: MB.Space.l) {
            if !plan.open.isEmpty {
                PlaceHeadline(title: CityTownText.headline(open: plan.open),
                              sentence: plan.open.count == 1 ? "The other cities open one by one as it fills up." : "Pick the one to \(founding ? "start in" : "show on your map").")
                ForEach(plan.open) { (row: CityTownRow) in card(row, selected: row.id == current && plan.open.count > 1, height: plan.open.count == 1 ? 220 : 150) }
                if let row = plan.open.first(where: { $0.id == current }) {
                    Button(founding || settle ? "Choose \(row.name)" : "Open the map of \(row.name)") { choose(row.id) }
                        .buttonStyle(BuildButtonStyle())
                        .accessibilityIdentifier("cities-open")
                }
            }
            VStack(spacing: 0) {
                ForEach(plan.held + plan.home) { (row: CityTownRow) in
                    line(row.name, row.mine ? CityTownText.held(row) : "Your home. Opens later", identifier: row.id, enabled: founding || settle ? row.canSettle : true) { choose(row.id) }
                }
                if let next = plan.next {
                    line("\(next.name) opens next", CityTownText.next(next, reads: CityTowns.shared.reads, date: BuildCityChoice.date), identifier: next.id, enabled: false) {}
                }
                if !plan.later.isEmpty {
                    line(plan.later.count == 1 ? "1 more city later" : "\(plan.later.count) more cities later", CityTownText.later(plan.later), identifier: "later", enabled: true) { showsLater.toggle() }
                    if showsLater {
                        ForEach(plan.later) { (row: CityTownRow) in
                            line(row.name, CityTownText.wait(row.opening, date: BuildCityChoice.date) ?? "", identifier: row.id, enabled: false) {}
                        }
                    }
                }
                ForEach(extra.filter { (c: BuildCityChoice) -> Bool in !rows.contains { $0.id == c.id } }) { (c: BuildCityChoice) in
                    line(c.name, c.detail, identifier: c.id, enabled: true) { choose(c.id) }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func choose(_ id: String) {
        MBHaptics.play(.tick)
        pick(id)
        popupClose?()
    }

    private func card(_ row: CityTownRow, selected on: Bool, height: CGFloat) -> some View {
        let shape = RoundedRectangle(cornerRadius: MB.Radius.stage, style: .continuous)
        return Button {
            MBHaptics.play(.select)
            selected = row.id
        } label: {
            BuildCityMap(city: row.id)
                .frame(maxWidth: .infinity)
                .frame(height: height)
                .clipped()
                .overlay(alignment: .bottomLeading) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(row.name).mbFace(24, 800, MB.ink, .title).lineLimit(1).minimumScaleFactor(0.6)
                        Text(CityTownText.card(row)).mbFace(13, 500, MB.ink).fixedSize(horizontal: false, vertical: true)
                        if let rent = rents.first(where: { $0.id == row.id }), !rent.rentWord.isEmpty {
                            Text(rent.rentWord).mbFace(13, 600, rent.rentTone)
                        }
                    }
                    .padding(MB.Space.m)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(MB.ground.opacity(0.8))
                }
                .clipShape(shape)
                .overlay(shape.strokeBorder(on ? MB.brass : .clear, lineWidth: MB.Stroke.icon))
                .contentShape(shape)
        }
        .buttonStyle(MBPressStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([row.name, CityTownText.card(row), rents.first { $0.id == row.id }?.rentWord ?? ""].filter { !$0.isEmpty }.joined(separator: ", "))
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("\(founding ? "found" : "build")-city-\(row.id)")
    }

    private func line(_ title: String, _ detail: String, identifier: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        VStack(spacing: 0) {
            MBHairline()
            Button(action: action) {
                HStack(spacing: MB.Space.m) {
                    VStack(alignment: .leading, spacing: MB.Space.xxs) {
                        Text(title).mbFace(16, 700, MB.ink)
                        Text(detail).mbFace(13, 500, MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: MB.Space.s)
                    if enabled { MBIconView(.chevron, size: MB.Icon.s, color: MB.inkSoft) }
                }
                .padding(.vertical, MB.Space.m)
                .frame(maxWidth: .infinity, minHeight: MB.Space.touch, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(MBPressStyle())
            .disabled(!enabled)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("\(founding ? "found" : "build")-city-\(identifier)\(enabled || identifier == "later" ? "" : "-closed")")
        }
    }
}
