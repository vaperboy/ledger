import SwiftUI
import GameCore
import Countries
import Property
import Businesses
import Simulation

struct CityAreaRow: View {
    var icon: MBIcon
    var tint: Color = MB.ink
    var title: String
    var detail: String = ""
    var value: String = ""

    var body: some View {
        VStack(spacing: 0) {
            MBHairline()
            HStack(spacing: MB.Space.s) {
                MBIconView(icon, size: MB.Icon.s, color: tint)
                VStack(alignment: .leading, spacing: 0) {
                    Text(title).mbFace(15, 600, MB.ink).fixedSize(horizontal: false, vertical: true)
                    if !detail.isEmpty { Text(detail).mbFace(12, 500, MB.inkSoft).fixedSize(horizontal: false, vertical: true) }
                }
                Spacer(minLength: MB.Space.s)
                if !value.isEmpty { Text(value).mbFace(15, 800, MB.ink, .figure).lineLimit(1).minimumScaleFactor(0.7).mbFixedUnlessLarge() }
            }
            .frame(minHeight: MB.Space.touch)
        }
        .accessibilityElement(children: .combine)
    }
}

struct CityAreaCard<Content: View>: View {
    var title: String
    var line: String
    var close: () -> Void
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            HStack(alignment: .top, spacing: MB.Space.s) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(title).mbFace(17, 800, MB.ink, .title).lineLimit(2)
                    Text(line).mbFace(12, 500, MB.inkSoft).lineLimit(2)
                }
                Spacer(minLength: MB.Space.s)
                Button(action: close) {
                    MBIconView(.close, size: MB.Icon.m, color: MB.ink)
                        .frame(width: MB.Space.touch, height: MB.Space.touch)
                        .contentShape(Rectangle())
                }
                .buttonStyle(MBPressStyle())
                .accessibilityLabel("Close")
                .accessibilityIdentifier("city-card-close")
            }
            content
        }
        .accessibilityElement(children: .contain)
    }
}

private enum CityAreaCardKind: Equatable {
    case week, streets, winner, rising(String)
}

struct CityAreaNotices: View {
    var summary: CityMapSummary
    @Binding var selection: String?
    @Environment(GameStore.self) private var store
    @State private var open: CityAreaCardKind?
    @State private var street: CityStreetRead?

    var body: some View {
        if let read = summary.read {
            let stamp: String = "\(read.countryCode).\(read.cityID).\(CityShared.shared.revision)"
            let rising: [CityRisingStreet] = store.memo("area.rising." + stamp) { $0.cityRising(in: read) } ?? []
            let notices: [CityStreetNotice] = store.memo("area.notices." + stamp) { $0.cityStreetNotices(in: read) } ?? []
            let weather: [CityWeatherRow] = store.memo("area.weather." + stamp) { $0.cityWeatherRows(cityID: read.cityID, countryCode: read.countryCode) } ?? []
            VStack(alignment: .leading, spacing: MB.Space.s) {
                switch open {
                case .week?: week(read, rows: weather)
                case .streets?: streets(read, rows: notices)
                case .winner?: winner(read)
                case .rising(let name)?: risingCard(rising.first { $0.street == name })
                case nil: chips(read, rising: rising, notices: notices, weather: weather)
                }
            }
            .task(id: read.cityID) { street = await store.loadCityStreet(CityKey(countryCode: read.countryCode, cityID: read.cityID)) }
        }
    }

    private func chips(_ read: CityMapRead, rising: [CityRisingStreet], notices: [CityStreetNotice], weather: [CityWeatherRow]) -> some View {
        MBHScroll {
            HStack(spacing: MB.Space.s) {
                BuildChip(title: "Street of the month", selected: false, identifier: "city-street-vote") {
                    store.push(.cityStreet(countryCode: read.countryCode, cityID: read.cityID))
                }
                if let winner = street?.winner {
                    BuildChip(title: "\(winner.street) won", selected: false, identifier: "city-street-winner") { open = .winner }
                }
                if !weather.isEmpty || store.engine?.weatherDays(countryCode: read.countryCode).contains(where: \.deliveriesLate) == true {
                    BuildChip(title: "This week", selected: false, identifier: "city-week") { open = .week }
                }
                if !notices.isEmpty {
                    BuildChip(title: "Your streets", selected: false, identifier: "city-your-streets") { open = .streets }
                }
                ForEach(rising) { (found: CityRisingStreet) in
                    BuildChip(title: "\(found.street) is rising", selected: false, identifier: "city-rising-\(found.street)") { open = .rising(found.street) }
                }
            }
        }
    }

    private func week(_ read: CityMapRead, rows: [CityWeatherRow]) -> some View {
        CityAreaCard(title: "This week", line: "What it does to your places", close: { open = nil }) {
            forecast(read)
            ForEach(rows) { (row: CityWeatherRow) in
                CityAreaRow(icon: icon(row.kind), tint: row.percent > 0 ? MB.gain : MB.loss, title: row.name,
                            detail: words(row.kind, good: row.percent > 0), value: CityAreaText.signed(row.percent))
            }
            late(read)
            if let first = rows.first {
                Button("Open \(first.name)") { store.openCompany(first.companyID) }
                    .buttonStyle(BuildButtonStyle())
                    .accessibilityIdentifier("city-week-company")
            }
        }
    }

    @ViewBuilder private func forecast(_ read: CityMapRead) -> some View {
        let days: [DayWeather] = store.engine?.weatherDays(countryCode: read.countryCode) ?? []
        if !days.isEmpty {
            HStack(spacing: MB.Space.xs) {
                ForEach(Array(days.enumerated()), id: \.offset) { (i: Int, day: DayWeather) in
                    VStack(spacing: MB.Space.xxs) {
                        Text(CityAreaText.weekday(day.day)).mbFace(11, 600, i == 0 ? MB.gain : MB.inkSoft).lineLimit(1).minimumScaleFactor(0.6)
                        MBIconView(icon(day.kind), size: MB.Icon.m, color: i == 0 ? MB.gain : MB.ink)
                        Text("\(Int(day.temperature.rounded()))\u{00B0}").mbFace(13, 800, MB.ink, .figure)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, MB.Space.s)
                    .background(RoundedRectangle(cornerRadius: MB.Radius.control, style: .continuous).fill(MBInk(i == 0 ? MB.selectedTop : MB.well)))
                    .accessibilityElement(children: .combine)
                }
            }
            .accessibilityIdentifier("city-forecast")
        }
    }

    @ViewBuilder private func late(_ read: CityMapRead) -> some View {
        if let day = store.engine?.weatherDays(countryCode: read.countryCode).first(where: { (d: DayWeather) -> Bool in d.deliveriesLate }) {
            CityAreaRow(icon: .truck, tint: MB.loss, title: "\(CityAreaText.weekday(day.day)): snow", detail: "Deliveries come a day late")
                .accessibilityIdentifier("city-snow-late")
        }
    }

    private func icon(_ kind: String) -> MBIcon {
        switch kind {
        case "rain", "mixed": return .rain
        case "snow", "cold": return .snow
        case "storm": return .storm
        case "sun", "heat": return .sun
        default: return .cloud
        }
    }

    private func words(_ kind: String, good: Bool) -> String {
        switch kind {
        case "rain": return good ? "Rain fills the tables inside" : "Rain keeps people away"
        case "snow": return good ? "Snow brings more calls" : "Snow keeps people home"
        case "storm": return good ? "The storm brings more calls" : "The storm keeps people home"
        case "heat": return good ? "Warm days bring more people" : "The heat keeps people away"
        default: return good ? "Better weather than usual" : "Worse weather than usual"
        }
    }

    private func streets(_ read: CityMapRead, rows: [CityStreetNotice]) -> some View {
        CityAreaCard(title: "On your streets", line: "From the city of \(read.cityName)", close: { open = nil }) {
            ForEach(rows) { (row: CityStreetNotice) in
                CityAreaRow(icon: row.roadworks ? .warning : .truck, tint: row.roadworks ? MB.loss : MB.gain,
                            title: row.tram ? "Tram stop on \(row.street)" : row.roadworks ? "Roadworks on \(row.street)" : "Station by \(row.street)",
                            detail: row.tram ? "Opens \(CityAreaText.date(row.opensAt)), more people pass" : row.roadworks ? "Fewer people pass while it lasts" : "More people pass your door",
                            value: CityAreaText.signed(row.percent))
            }
            if let name = rows.first?.street, let place = read.places.first(where: { $0.status == .mine && CityAreaView.street($0.place.address) == name }) {
                Button("Show on the map") {
                    open = nil
                    selection = place.id
                }
                .buttonStyle(BuildButtonStyle())
                .accessibilityIdentifier("city-streets-show")
            }
        }
    }

    @ViewBuilder private func winner(_ read: CityMapRead) -> some View {
        if let won = street?.winner {
            let company: Int? = store.engine?.cityStreetHasMine(won.street, in: read)
            CityAreaCard(title: "\(won.street) won with \(won.votes) votes", line: company == nil ? "Street of the month" : "Your business is on this street", close: { open = nil }) {
                CityStreetPlaque(street: won.street, month: CityStreetMonth.name(won.month))
                CityAreaRow(icon: .check, tint: MB.gain, title: "Plaque stays on the street", detail: "Everyone in the city sees it")
                let others: [CityStreetRead.Tally] = (street?.podium ?? []).filter { $0.street != won.street }
                if let second = others.first {
                    CityAreaRow(icon: .team,
                                title: others.count > 1 ? "\(second.street) second, \(others[1].street) third" : "\(second.street) second",
                                detail: others.count > 1 ? "\(second.votes) and \(others[1].votes) votes" : "\(second.votes) votes")
                }
                if let company {
                    Button("See your business") { store.openCompany(company) }
                        .buttonStyle(BuildButtonStyle())
                        .accessibilityIdentifier("city-winner-company")
                }
            }
        }
    }

    @ViewBuilder private func risingCard(_ found: CityRisingStreet?) -> some View {
        if let found {
            CityAreaCard(title: "\(found.street) is up and coming",
                         line: found.cheaperPercent > 0 ? "Places are \(CityAreaText.percent(found.cheaperPercent)) cheaper than the city average" : "No longer cheaper than the city", close: { open = nil }) {
                if found.cafes > 0 { CityAreaRow(icon: .check, tint: MB.gain, title: found.cafes == 1 ? "1 café or restaurant" : "\(found.cafes) cafés and restaurants") }
                if found.renovated > 0 { CityAreaRow(icon: .check, tint: MB.gain, title: found.renovated == 1 ? "1 home done up" : "\(found.renovated) homes done up") }
                if found.parks > 0 { CityAreaRow(icon: .check, tint: MB.gain, title: "A park close by") }
                CityAreaRow(icon: .info, title: "Not certain. Some streets stop rising.")
                Button("See homes for sale") { store.openApp(.airStay) }
                    .buttonStyle(BuildButtonStyle())
                    .accessibilityIdentifier("city-rising-homes")
            }
        }
    }
}

enum CityStreetMonth {
    static let names = ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"]

    static func name(_ key: String) -> String {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 2, (1...12).contains(parts[1]) else { return key }
        return "\(names[parts[1] - 1]) \(parts[0])"
    }
}

struct CityStreetPlaque: View {
    var street: String
    var month: String

    var body: some View {
        VStack(spacing: 0) {
            Text("STREET OF THE MONTH").mbFace(11, 800, CityAreaTones.plaqueInk)
            Text(street).mbFace(19, 800, CityAreaTones.plaqueInk, .title).lineLimit(1).minimumScaleFactor(0.6)
            Text(month).mbFace(12, 600, CityAreaTones.plaqueInk)
        }
        .padding(.vertical, MB.Space.s)
        .padding(.horizontal, MB.Space.l)
        .background(RoundedRectangle(cornerRadius: MB.Space.s, style: .continuous).fill(CityAreaTones.plaque))
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("city-plaque")
    }
}

struct CityNoiseRows: View {
    var note: CityNoiseNote

    var body: some View {
        VStack(spacing: 0) {
            CityAreaRow(icon: .close, tint: MB.loss, title: "Homes next door", detail: "Worth less", value: CityAreaText.signed(-note.homeDropPercent))
            CityAreaRow(icon: .check, tint: MB.gain, title: "A filter helps", detail: "\(CityAreaText.percent(note.filterPercent)) less noise and smoke, parks help too")
        }
        .accessibilityIdentifier("city-noise-note")
    }
}

struct CityLandRows: View {
    var rows: [CityLandRow]

    var body: some View {
        VStack(spacing: 0) {
            ForEach(rows) { (row: CityLandRow) in
                if let yield = row.yieldPercent {
                    CityAreaRow(icon: .check, tint: MB.gain, title: "\(CityLandText.name(row.resource)) found", detail: CityLandText.wantedBy(row.resource), value: CityAreaText.percent(yield))
                } else if let chance = row.chancePercent {
                    CityAreaRow(icon: .question, title: "\(CityLandText.name(row.resource)) not checked", detail: "A survey may find it", value: CityAreaText.percent(chance))
                } else {
                    CityAreaRow(icon: .close, tint: MB.loss, title: "No \(CityLandText.name(row.resource).lowercased()) here", detail: "Without it you get \(CityAreaText.percent(AreaTuning.bundled.resources.yieldWithout))")
                }
            }
        }
        .accessibilityIdentifier("city-land")
    }
}

enum CityLandText {
    static func wantedBy(_ resource: AreaResource) -> String {
        switch resource {
        case .soil: return "Farms and vineyards want this"
        case .oil: return "Oil companies want this"
        case .fishing: return "Salmon farms want this"
        case .forest, .stone: return "What you make from it here"
        }
    }

    static func name(_ resource: AreaResource) -> String {
        switch resource {
        case .soil: return "Soil"
        case .forest: return "Forest"
        case .stone: return "Stone"
        case .oil: return "Oil"
        case .fishing: return "Fishing water"
        }
    }
}

struct CityLegendPill: View {
    var text: String
    var words: [CityLegendWord]

    var body: some View {
        HStack(spacing: MB.Space.m) {
            ForEach(words, id: \.text) { (word: CityLegendWord) in
                HStack(spacing: MB.Space.xs) {
                    swatch(word.look).frame(width: MB.Space.m, height: MB.Space.m)
                    Text(word.text).mbFace(13, 700, CityMapGlass.ink).lineLimit(1).minimumScaleFactor(0.7)
                }
            }
        }
        .padding(.horizontal, MB.Space.m)
        .padding(.vertical, MB.Space.s)
        .background(Capsule().fill(CityMapGlass.fill))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text)
        .accessibilityIdentifier("city-legend")
    }

    @ViewBuilder private func swatch(_ look: CityLegendWord.Look) -> some View {
        switch look {
        case .good: Circle().fill(Color(cgColor: CityMapTones.colour(CityMapTones.go)))
        case .bad: Circle().fill(Color(cgColor: CityMapTones.colour(CityMapTones.stop)))
        case .plain: Circle().strokeBorder(CityMapGlass.ink.opacity(0.7), lineWidth: MB.Stroke.icon)
        case .outline: Rectangle().strokeBorder(Color(cgColor: CityMapTones.colour(CityMapTones.freeBuilding)), lineWidth: MB.Stroke.rim)
        }
    }
}

enum CityAreaText {
    static func percent(_ points: Int) -> String { Figures.percent(Double(points) / 100, decimals: 0) }

    static func signed(_ points: Int) -> String { (points > 0 ? "+" : points < 0 ? "-" : "") + percent(abs(points)) }

    static func weekday(_ day: Int) -> String {
        let names: [String] = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]
        return names[min(6, max(0, day))]
    }

    static func date(_ seconds: Double?) -> String {
        seconds.map { Date(timeIntervalSince1970: $0).formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)) } ?? ""
    }
}

struct CityReputationRows: View {
    var read: AreaReputationRead

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            CityAreaRow(icon: .people, tint: read.good ? MB.gain : MB.ink, title: "Your name in this city",
                        detail: read.good ? "Better staff and quicker permits" : "Better staff and quicker permits from \(read.goodFrom)", value: "\(read.score)")
            ForEach(read.lines) { (line: AreaReputationLine) in
                CityAreaRow(icon: line.points > 0 ? .check : line.points < 0 ? .close : .minus, tint: line.points > 0 ? MB.gain : line.points < 0 ? MB.loss : MB.inkSoft,
                            title: line.text, value: line.points == 0 ? "" : line.points > 0 ? "+\(line.points)" : "\(line.points)")
            }
        }
        .accessibilityIdentifier("city-reputation")
    }
}
