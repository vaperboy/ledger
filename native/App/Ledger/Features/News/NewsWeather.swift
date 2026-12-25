import SwiftUI
import GameCore
import Businesses
import Simulation
import Countries

struct WeatherPlace: Equatable, Sendable {
    let code: String
    let label: String
}

struct WeatherWarningLine: Equatable, Sendable {
    let id: String
    let title: String
    let kind: String
    let names: String
}

struct WeatherNowLine: Equatable, Sendable {
    let city: String
    let kind: String
    let temperature: Double
    let word: String
    let rainyLine: String
    let normalNote: String
}

struct WeatherWeekLine: Equatable, Sendable {
    let id: Int
    let dateText: String
    let kind: String
    let word: String
    let uncertain: Bool
    let range: String
    let isStorm: Bool
}

struct WeatherCompanyLine: Equatable, Sendable {
    let id: Int
    let name: String
    let kind: String
    let effects: String
    let customers: Double?
}

struct WeatherSummary: ScreenSummary {
    let countries: [WeatherPlace]
    let selected: String
    let warnings: [WeatherWarningLine]
    let now: WeatherNowLine
    let ahead: [WeatherWeekLine]
    let companies: [WeatherCompanyLine]

    static func key(_ country: String?) -> String { "news.weather.\(country ?? "")" }

    static func make(_ e: GameEngine, country: String?) -> WeatherSummary {
        var codes: [String] = [e.state.homeCountryCode]
        for co in e.state.companies where co.status == .open && !codes.contains(co.countryCode) { codes.append(co.countryCode) }
        let cc: String = country ?? codes.first ?? e.state.homeCountryCode
        let places: [WeatherPlace] = codes.map { WeatherPlace(code: $0, label: WeatherCity.name(e, $0) + ", " + (e.data.countries[$0]?.name ?? $0)) }
        let forecast = e.weatherForecast(countryCode: cc)
        let big: [WeatherEvents.BigWarning] = e.bigWeatherWarnings()
        let warnings: [WeatherWarningLine] = big.map { w in
            WeatherWarningLine(
                id: w.countryCode,
                title: w.title,
                kind: w.kind,
                names: w.companyIDs.compactMap { e.state.company($0)?.name }.joined(separator: ", ")
            )
        }
        let againstNormal: Double = forecast.now.againstNormal
        let note: String = againstNormal > 0.1 ? "Nicer than usual" : (againstNormal < -0.1 ? "Worse than usual" : "Usual for the month")
        let days: Int = forecast.now.rainyDays
        let now = WeatherNowLine(
            city: WeatherCity.name(e, cc),
            kind: forecast.now.kind,
            temperature: forecast.now.temperature,
            word: WeatherText.word(forecast.now.kind),
            rainyLine: "\(days) rainy day\(days == 1 ? "" : "s") this week",
            normalNote: note
        )
        let ahead: [WeatherWeekLine] = forecast.ahead.map { d in
            WeatherWeekLine(
                id: d.week,
                dateText: GameCalendar.dateString(week: d.week),
                kind: d.kind,
                word: WeatherText.word(d.kind),
                uncertain: d.uncertain,
                range: "\(Int(saturating: d.temperatureLow.rounded()))–\(Int(saturating: d.temperatureHigh.rounded()))°",
                isStorm: d.kind == "storm"
            )
        }
        let open: [Company] = e.state.companies.filter { $0.status == .open && $0.countryCode == cc }
        let companies: [WeatherCompanyLine] = open.map { co in
            let line = e.weatherLine(companyID: co.id)
            return WeatherCompanyLine(id: co.id, name: co.name, kind: line?.kind ?? "mixed", effects: effects(line), customers: line.map { WeatherEvents.customers(weather: $0.weather, tourists: $0.tourists) })
        }
        return WeatherSummary(countries: places, selected: cc, warnings: warnings, now: now, ahead: ahead, companies: companies)
    }

    static func effects(_ l: (weather: Double, tourists: Double, workingTime: Double, kind: String)?) -> String {
        guard let l else { return "Its first weather reading arrives on Monday" }
        var parts: [String] = []
        if abs(l.weather - 1) >= 0.03 { parts.append("the weather brings \(WeatherText.share(l.weather)) \(l.weather > 1 ? "more" : "fewer") customers") }
        if abs(l.tourists - 1) >= 0.03 { parts.append("\(WeatherText.share(l.tourists)) \(l.tourists > 1 ? "more" : "fewer") tourists come now") }
        if l.workingTime < 0.97 { parts.append("working time \(WeatherText.pct(l.workingTime))") }
        if parts.isEmpty { return "Not moved by much this week" }
        let text: String = parts.joined(separator: " · ")
        return text.prefix(1).uppercased() + text.dropFirst()
    }
}

struct WeatherSection: View {
    @Environment(GameStore.self) var store
    @State private var chosen: String? = nil

    var body: some View {
        let s: WeatherSummary? = store.summary(WeatherSummary.key(chosen)) { WeatherSummary.make($0, country: chosen) }
        VStack(spacing: MB.Space.gutter) {
            if let s {
                ForEach(s.warnings, id: \.id) { warning in WeatherWarningCard(line: warning) }
                if s.countries.count > 1 {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: MB.Space.s) {
                            ForEach(s.countries, id: \.code) { place in
                                InboxChip(title: place.label, isOn: place.code == s.selected, identifier: "weather-city-\(place.code)") { chosen = place.code }
                            }
                        }
                    }
                }
                WeatherNowCard(line: s.now)
                weeks(s)
                companies(s)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("weather-app")
    }

    private func weeks(_ s: WeatherSummary) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("The weeks ahead").mbText(.cardTitle)
            if s.ahead.isEmpty {
                Text("The forecast for the weeks ahead arrives on Monday.").mbText(.body, color: MB.inkSoft)
            }
            ForEach(s.ahead, id: \.id) { d in
                MBRow(
                    title: "Week of " + d.dateText,
                    subtitle: d.word + (d.uncertain ? " · uncertain" : ""),
                    leading: { WeatherIconWell(kind: d.kind, tint: d.isStorm ? MB.loss : MB.inkSoft) },
                    trailing: { Text(d.range).mbText(.rowFigure).monospacedDigit() }
                )
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
    }

    private func companies(_ s: WeatherSummary) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("Your companies here").mbText(.cardTitle)
            if s.companies.isEmpty {
                Text("You have no open company in this country. The forecast above is for the city itself.").mbText(.body, color: MB.inkSoft)
            }
            ForEach(s.companies, id: \.id) { c in
                MBRow(
                    title: c.name,
                    subtitle: c.effects,
                    leading: { WeatherIconWell(kind: c.kind, tint: MB.inkSoft) },
                    trailing: {
                        if let customers = c.customers, abs(customers - 1) >= 0.03 {
                            MBPill(text: WeatherText.pct(customers), direction: customers >= 1 ? .up : .down)
                        }
                    }
                )
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
    }
}

enum WeatherText {
    static func word(_ kind: String) -> String { WeatherEvents.kindWords[kind] ?? kind.capitalized }
    static func deg(_ t: Double) -> String {
        Measurement(value: t.rounded(), unit: UnitTemperature.celsius)
            .formatted(.measurement(width: .narrow, usage: .asProvided, numberFormatStyle: .number.precision(.fractionLength(0))))
    }
    static func share(_ f: Double) -> String { Figures.percent(abs(f - 1), decimals: 0) }
    static func pct(_ f: Double) -> String { (f >= 1 ? "+" : "−") + "\(Figures.percent(abs(f - 1), decimals: 0))" }
    static func icon(_ kind: String) -> MBIcon {
        switch kind {
        case "sun", "heat": return .sun
        case "rain": return .rain
        case "snow", "cold": return .snow
        case "storm": return .storm
        default: return .cloud
        }
    }
}

enum WeatherCity {
    static func name(_ e: GameEngine, _ cc: String) -> String {
        let id: String = e.state.companies.first(where: { $0.status == .open && $0.countryCode == cc })?.cityID ?? e.state.player.cityID
        return e.data.countries.city(id, preferring: cc)?.city.name ?? (e.data.countries[cc]?.name ?? cc)
    }
}

private struct WeatherIconWell: View {
    let kind: String
    let tint: Color

    var body: some View {
        MBIconView(WeatherText.icon(kind), size: MB.Icon.m, color: tint)
            .frame(width: 36, height: 36)
            .mbFixedWell(radius: 18)
    }
}

private struct WeatherWarningCard: View {
    @Environment(GameStore.self) var store
    let line: WeatherWarningLine

    var body: some View {
        let icon: MBIcon = line.kind == "storm" ? .storm : (line.kind == "heat" ? .sun : .rain)
        HStack(spacing: MB.Space.m) {
            MBIconView(icon, size: MB.Icon.l, color: MB.caution)
                .frame(width: 44, height: 44)
                .mbFixedWell(radius: 22)
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                HStack(spacing: MB.Space.s) {
                    MBStatusPill(text: "Warning", state: .tight)
                    if store.isNew(.inbox, "w" + line.title) { MBNewDot() }
                }
                Text(line.title).mbText(.name).multilineTextAlignment(.leading)
                Text("Can hit: " + line.names).mbText(.caption, color: MB.inkSoft)
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
        .overlay(alignment: .leading) { Rectangle().fill(MB.caution).frame(width: 2) }
        .accessibilityElement(children: .combine)
    }
}

private struct WeatherNowCard: View {
    let line: WeatherNowLine
    @Environment(\.mbPalette) private var palette

    private var radius: CGFloat { palette.isPhone ? palette.look.radii.card : MB.Radius.card }

    var body: some View {
        VStack(spacing: MB.Space.xs) {
            Text(line.city).mbText(.cardTitle)
            MBIconView(WeatherText.icon(line.kind), size: MB.Icon.l, color: MB.ink)
            Text(WeatherText.deg(line.temperature)).mbText(.heroFigure).monospacedDigit()
            Text(line.word).mbText(.name, color: MB.inkSoft)
            Text(line.rainyLine + " · " + line.normalNote).mbText(.caption)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .mbCard()
        .background { WeatherSky(kind: line.kind).clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous)).padding(MB.Stroke.hair) }
        .frame(height: 220)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(line.city), \(Int(saturating: line.temperature.rounded())) degrees, \(line.word.lowercased()), \(line.rainyLine.lowercased()), \(line.normalNote.lowercased())")
    }
}

private struct WeatherSky: View {
    let kind: String
    @Environment(\.mbAmbient) private var ambient
    @State private var visible = true

    private enum Family { case sun, cloud, rain, snow, storm }

    private var family: Family {
        switch kind {
        case "sun", "heat": return .sun
        case "rain": return .rain
        case "snow", "cold": return .snow
        case "storm": return .storm
        default: return .cloud
        }
    }

    private var tint: Color {
        switch family {
        case .sun: return MB.brassHi
        case .rain, .storm: return MB.info
        case .snow: return MB.ink
        case .cloud: return MB.inkFaint
        }
    }

    var body: some View {
        let running: Bool = ambient.isRunning && visible
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !running)) { context in
            let t: Double = running ? context.date.timeIntervalSinceReferenceDate : 0
            Canvas { gc, size in
                draw(&gc, size: size, t: t)
            }
        }
        .background(LinearGradient(colors: [tint.opacity(0.18), .clear], startPoint: .top, endPoint: .bottom))
        .onScrollVisibilityChange(threshold: 0.2) { visible = $0 }
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }

    private func unit(_ i: Int, _ salt: Double) -> Double {
        let v: Double = sin(Double(i) * 12.9898 + salt * 78.233) * 43758.5453
        return v - v.rounded(.down)
    }

    private func draw(_ gc: inout GraphicsContext, size: CGSize, t: Double) {
        switch family {
        case .sun:
            let breath: Double = 0.8 + 0.2 * sin(t / 6 * 2 * Double.pi)
            let center = CGPoint(x: size.width - 20, y: 20)
            let glow = Path(ellipseIn: CGRect(x: center.x - 80, y: center.y - 80, width: 160, height: 160))
            gc.fill(glow, with: .radialGradient(Gradient(colors: [MB.brassHi.opacity(0.45 * breath), .clear]), center: center, startRadius: 0, endRadius: 80))
        case .cloud:
            drawClouds(&gc, size: size, t: t)
        case .rain:
            drawRain(&gc, size: size, t: t)
        case .storm:
            drawRain(&gc, size: size, t: t)
            let p: Double = t.truncatingRemainder(dividingBy: 6)
            if p < 0.3 {
                let a: Double = p < 0.06 ? 0.22 * p / 0.06 : 0.22 * (1 - (p - 0.06) / 0.24)
                gc.fill(Path(CGRect(origin: .zero, size: size)), with: .color(MB.inkBright.opacity(a)))
            }
        case .snow:
            for i in 0..<30 {
                let x0: Double = unit(i, 1) * size.width
                let y0: Double = unit(i, 2) * size.height
                let r: Double = 1 + unit(i, 3)
                let y: Double = (y0 + t * 30).truncatingRemainder(dividingBy: size.height + 4)
                let x: Double = x0 + 6 * sin(t * 0.8 + Double(i))
                gc.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)), with: .color(MB.ink.opacity(0.5)))
            }
        }
    }

    private func drawClouds(_ gc: inout GraphicsContext, size: CGSize, t: Double) {
        for i in 0..<3 {
            let r: Double = 40 + unit(i, 4) * 20
            let x: Double = unit(i, 5) * size.width + 12 * sin(t / 14 * 2 * Double.pi + Double(i))
            let y: Double = 20 + unit(i, 6) * size.height * 0.5
            gc.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)), with: .color(MB.ink.opacity(0.06)))
        }
    }

    private func drawRain(_ gc: inout GraphicsContext, size: CGSize, t: Double) {
        let slant: Double = 12 * Double.pi / 180
        let span: Double = size.height + 20
        for i in 0..<40 {
            let x0: Double = unit(i, 7) * size.width
            let y0: Double = unit(i, 8) * span
            let y: Double = (y0 + t * 260).truncatingRemainder(dividingBy: span) - 10
            let x: Double = x0 + y * tan(slant)
            var p = Path()
            p.move(to: CGPoint(x: x, y: y))
            p.addLine(to: CGPoint(x: x + 10 * sin(slant), y: y + 10 * cos(slant)))
            gc.stroke(p, with: .color(MB.info.opacity(0.35)), lineWidth: 1)
        }
    }
}
