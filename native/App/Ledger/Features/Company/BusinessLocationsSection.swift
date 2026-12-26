import SwiftUI
import GameCore
import Countries
import Finance
import Businesses
import Simulation

struct PlaceRow: Equatable, Sendable, Identifiable {
    var line: BusinessLocations.Line
    var picture: MBArtKey
    var detail: String
    var figure: String
    var figureNote: String
    var closed: Bool
    var payback: String = ""
    var id: Int { line.id }
}

struct PlacesSummary: ScreenSummary {
    var rows: [PlaceRow]
    var capacityUse: Double?
    var monthlyRent: Double
    var squareMetres: Double
    var leaseMonthsLeft: Int?
    var currency: Currency
    var unplaced: String = ""

    var headline: String { rows.count == 1 ? "One place" : "\(rows.count) places" }

    static func make(_ e: GameEngine, companyID: Int) -> PlacesSummary {
        let currency: Currency = e.homeCurrency
        let lines: [BusinessLocations.Line] = e.locationLines(companyID: companyID)
        let trade: String = e.state.company(companyID)?.type ?? ""
        let fallbackKind: String? = e.tradeInfo(companyID: companyID)?.premisesKind
        let records = e.state.locationRecords(ofBusiness: companyID)
        let own: [Int: PlaceFigures] = e.placeFigures(companyID: companyID)
        let manyCities: Bool = Set(lines.map { (l: BusinessLocations.Line) -> String in l.cityName }).count > 1
        let rows: [PlaceRow] = lines.enumerated().map { (pair: (offset: Int, element: BusinessLocations.Line)) -> PlaceRow in
            let l: BusinessLocations.Line = pair.element
            let kind: String? = records.first { $0.ref == l.building }.flatMap { e.state.premises(of: $0).kind } ?? fallbackKind
            var parts: [String] = []
            if l.isFlagship && lines.count > 1 { parts.append("Main") }
            if manyCities && !l.cityName.isEmpty { parts.append(l.cityName) }
            let mine: PlaceFigures? = own[l.id]
            parts.append((l.owned ? "Owned" : "Rented") + ", \(Int(l.squareMetres.rounded())) m\u{00B2}")
            if let seats = mine?.seats { parts.append("\(seats) seats") }
            if !l.owned && mine?.profit != nil { parts.append("rent " + currency.compact(l.monthlyRent)) }
            var figure: String = l.owned ? "Owned" : currency.compact(l.monthlyRent)
            var note: String = l.owned ? "" : "a month"
            if let profit = mine?.profit {
                figure = (profit < 0 ? "-" : "+") + currency.compact(abs(profit))
                note = "a month"
            }
            let back: StorePayback? = e.storePayback(companyID: companyID, building: l.id)
            if let recent = back?.monthly, mine?.profit != nil {
                figure = (recent < 0 ? "-" : "+") + currency.compact(abs(recent))
                note = "a month"
            }
            var closed = false
            switch l.status {
            case .trading: break
            case .fittingOut(let weeks):
                parts.append("Not open")
                parts.append(weeks == 1 ? "1 week to open" : "\(weeks) weeks to open")
                figure = "\(mine?.ready ?? 0) of \(mine?.steps ?? Stores.readySteps)"
                note = "ready"
            case .noStaff(let role):
                parts.append("Needs a spare \(role.lowercased())")
                (figure, note, closed) = ("Closed", "", true)
            case .noEquipment(let name):
                parts.append("Needs a spare \(name.lowercased())")
                (figure, note, closed) = ("Closed", "", true)
            }
            return PlaceRow(line: l, picture: TradeArt.hero(tradeID: trade, premisesKind: kind, squareMetres: l.squareMetres, companyID: companyID + pair.offset),
                            detail: parts.joined(separator: " \u{00B7} "), figure: figure, figureNote: note, closed: closed,
                            payback: back?.text ?? "")
        }
        var months: Int?
        if let main = lines.first(where: { (l: BusinessLocations.Line) -> Bool in l.isFlagship }), !main.owned,
           let lease = PremisesLease.lease(e.state, building: main.building) {
            months = max(0, (lease.endsOnDay ?? lease.termEndDay) - PremisesLease.today(e.state)) / MarketCalendar.monthDays
        }
        return PlacesSummary(rows: rows, capacityUse: e.operationsFigures(companyID: companyID)?.capacityUse,
                             monthlyRent: lines.reduce(0) { $0 + $1.monthlyRent },
                             squareMetres: lines.reduce(0) { $0 + $1.squareMetres },
                             leaseMonthsLeft: months, currency: currency,
                             unplaced: lines.isEmpty ? e.companyStorePaybacks(companyID: companyID).first?.payback.text ?? "" : "")
    }

    var facts: [MBFigureItem] {
        var out: [MBFigureItem] = []
        if let use = capacityUse {
            out.append(MBFigureItem(label: "Capacity used", value: Figures.percent(min(1, max(0, use)), decimals: 0)))
        }
        out.append(MBFigureItem(label: "Rent a month", value: monthlyRent > 0 ? currency.compact(monthlyRent) : "None"))
        if let months = leaseMonthsLeft {
            out.append(MBFigureItem(label: "Left on lease", value: months == 1 ? "1 month" : "\(months) months"))
        } else {
            out.append(MBFigureItem(label: "Space", value: "\(Int(squareMetres.rounded())) m\u{00B2}"))
        }
        return out
    }
}

struct BusinessLocationsSection: View {
    @Environment(GameStore.self) var store
    var companyID: Int
    var page: Bool = false
    @State private var adding = false

    var body: some View {
        if let e = store.engine, e.state.company(companyID) != nil {
            let summary: PlacesSummary = store.summary("places.\(companyID)") { (engine: GameEngine) -> PlacesSummary in
                PlacesSummary.make(engine, companyID: companyID)
            } ?? PlacesSummary.make(e, companyID: companyID)
            layout(summary, e)
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("business-locations")
                .mbSheet(isPresented: $adding, title: "Add a location" + (store.engine?.state.company(companyID).map { " \u{00B7} \($0.name)" } ?? ""), detent: .page) {
                    OpenStoreFlow(companyID: companyID, done: { adding = false })
                        .environment(store)
                        .modifier(CompanyColours(companyID: companyID))
                }
        }
    }

    @ViewBuilder private func layout(_ summary: PlacesSummary, _ e: GameEngine) -> some View {
        if page {
            VStack(alignment: .leading, spacing: MB.Space.l) {
                pictures(summary)
                Text(e.canOpenLocations ? summary.headline + ", room for more" : summary.headline)
                    .mbText(.pageTitle, color: MB.inkBright)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                list(summary)
                MBFigureGrid(items: summary.facts, columns: summary.facts.count)
                    .mbCard()
                actions(e)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            VStack(alignment: .leading, spacing: MB.Space.m) {
                Text(summary.rows.count > 1 ? "Locations" : "Location").mbText(.cardTitle, color: MB.inkBright)
                list(summary)
                addRow(e)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .mbCard()
        }
    }

    private func pictures(_ summary: PlacesSummary) -> some View {
        HStack(alignment: .bottom, spacing: MB.Space.m) {
            ForEach(Array(summary.rows.prefix(2).enumerated()), id: \.element.id) { (pair: (offset: Int, element: PlaceRow)) in
                PlaceArtLayer(key: .look(pair.element.line.building)) { MBArt(pair.element.picture, contentMode: .fit) }
                    .frame(maxWidth: .infinity)
                    .frame(height: pair.offset == 0 ? 180 : 130)
            }
        }
        .accessibilityHidden(true)
    }

    private func list(_ summary: PlacesSummary) -> some View {
        VStack(spacing: 0) {
            ForEach(summary.rows) { (r: PlaceRow) in
                MBHairline()
                Button { MBHaptics.play(.tick); open(r.line) } label: { row(r) }
                    .buttonStyle(MBRowButtonStyle())
                    .accessibilityIdentifier("location-\(r.id)")
            }
            MBHairline()
            if !summary.unplaced.isEmpty {
                Text(summary.unplaced).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, MB.Space.s)
                    .accessibilityIdentifier("location-payback")
            }
        }
    }

    private func open(_ line: BusinessLocations.Line) {
        if let spot = store.cityKey(of: line.building) {
            store.push(.cityPlace(countryCode: spot.key.countryCode, cityID: spot.key.cityID, placeID: spot.placeID))
        } else {
            store.push(.businessPlace(companyID, line.building.id))
        }
    }

    private func row(_ r: PlaceRow) -> some View {
        HStack(spacing: MB.Space.m) {
            PlaceArtLayer(key: .look(r.line.building)) { MBArt(r.picture, contentMode: .fit) }
                .frame(width: MB.Space.touch, height: MB.Space.touch)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text(r.line.title).mbText(.name, color: MB.ink)
                Text(r.detail).mbText(.caption, color: MB.inkSoft)
                if !r.payback.isEmpty {
                    Text(r.payback).mbText(.caption, color: MB.ink)
                        .accessibilityIdentifier("location-payback-\(r.id)")
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: MB.Space.s)
            VStack(alignment: .trailing, spacing: MB.Space.xxs) {
                Text(r.figure).mbText(.rowFigure, color: r.closed ? MB.caution : MB.ink)
                if !r.figureNote.isEmpty { Text(r.figureNote).mbText(.caption, color: MB.inkSoft) }
            }
        }
        .padding(.vertical, MB.Space.s)
        .frame(maxWidth: .infinity, minHeight: MB.Space.touch, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private func actions(_ e: GameEngine) -> some View {
        VStack(spacing: MB.Space.m) {
            HStack(spacing: MB.Space.m) {
                Button {
                    MBHaptics.play(.tick)
                    store.openAirStay(companyID: companyID)
                } label: {
                    Text("Move").frame(maxWidth: .infinity)
                }
                .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                .accessibilityIdentifier("places-move")
                if e.canOpenLocations {
                    Button { MBHaptics.play(.tick); adding = true } label: {
                        Text("Open another").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                    .accessibilityIdentifier("location-add")
                }
            }
            if !e.canOpenLocations { locked(e) }
        }
    }

    @ViewBuilder private func addRow(_ e: GameEngine) -> some View {
        if e.canOpenLocations {
            Button { MBHaptics.play(.tick); adding = true } label: {
                MBRow(title: "Add a location", subtitle: "Another building for the same business", chevron: true,
                      leading: { MBIconView(.plus, size: 20, color: MB.brass) })
            }
            .buttonStyle(MBRowButtonStyle())
            .accessibilityIdentifier("location-add")
        } else {
            locked(e)
        }
    }

    private func locked(_ e: GameEngine) -> some View {
        let p: LevelGates.Progress = LevelGates.progress(.chain, e.state)
        return Self.moreLocationsCard(p)
    }

    static func moreLocationsCard(_ p: LevelGates.Progress) -> some View {
        MBLockedCard(title: "More locations", requirement: LevelGates.lockLine(.chain), progress: p.fraction, progressText: "\(p.xpToGo) XP to go")
    }
}
