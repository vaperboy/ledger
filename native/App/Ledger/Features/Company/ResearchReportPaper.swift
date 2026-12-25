import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

enum ResearchWords {
    static func title(_ report: ResearchReport) -> String {
        report.optionID == "benchmark" ? "Your prices against others" : report.title
    }

    static func reference(_ id: Int) -> String { "LMR-" + String(format: "%05d", id) }

    static func against(_ change: Double) -> String {
        if (abs(change) * 100).rounded() < 1 { return "at market price" }
        return "\(Figures.percent(abs(change), decimals: 0)) \(change < 0 ? "below" : "above")"
    }

    static func signed(_ change: Double) -> String {
        if (abs(change) * 100).rounded() < 1 { return Figures.percent(0, decimals: 0) }
        return (change < 0 ? "\u{2212}" : "+") + Figures.percent(abs(change), decimals: 0)
    }
}

struct ResearchReportPaper: View {
    @Environment(GameStore.self) private var store
    var engine: GameEngine
    var company: Company
    var report: ResearchReport
    var back: () -> Void
    var close: () -> Void
    var add: (Bool) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.l) {
            paper
            VStack(spacing: MB.Space.s) {
                Button(action.title) { MBHaptics.play(.tick); action.go() }
                    .buttonStyle(MBPrimaryButtonStyle(size: .large))
                    .accessibilityIdentifier("research-action")
                Button("Back to research") { back() }
                    .buttonStyle(MBQuietButtonStyle(textOnly: true))
                    .frame(maxWidth: .infinity, minHeight: MB.Space.touch)
                    .accessibilityIdentifier("research-back")
            }
        }
        .mbSheetTitle(ResearchWords.title(report))
    }

    private var paper: some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
                Text("Magnate Market Research").mbText(.bodyStrong)
                Spacer(minLength: MB.Space.s)
                Text(GameCalendar.dateString(week: report.day / 7, dayOffset: report.day % 7)).mbText(.caption, color: MB.inkSoft)
            }
            Text(company.name).mbText(.caption, color: MB.inkSoft)
            Rectangle().fill(MB.brass).frame(height: MB.Stroke.icon)
            if let facts = report.facts {
                content(facts)
                advice(words(facts))
            } else {
                plain
            }
            Text("Ref " + ResearchWords.reference(report.id)).mbText(.caption, color: MB.inkSoft)
        }
        .padding(MB.Space.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbPaperInk()
        .background(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous).fill(MB.paper))
        .accessibilityIdentifier("research-paper")
    }

    @ViewBuilder private var plain: some View {
        ForEach(report.findings, id: \.self) { (line: String) in
            Text(line).mbText(.body).fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder private func content(_ f: ResearchFacts) -> some View {
        switch report.optionID {
        case "forecast": forecast(f)
        case "rivals": rivals(f)
        case "benchmark": prices(f)
        default: product(f)
        }
    }

    private func headline(_ title: String, _ line: String = "") -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            Text(title).mbText(.pageTitle).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
            if !line.isEmpty { Text(line).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true) }
        }
    }

    private func part(_ title: String) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            Text(title).mbText(.bodyStrong)
            MBHairline()
        }
    }

    private func advice(_ text: String) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            Text("What to do").mbText(.bodyStrong)
            Text(text).mbText(.body).fixedSize(horizontal: false, vertical: true)
        }
        .padding(MB.Space.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: MB.Radius.control, style: .continuous).fill(MB.brass.opacity(0.18)))
    }

    private func words(_ f: ResearchFacts) -> String {
        switch report.optionID {
        case "forecast":
            let order: String = f.total < 0 ? "Order less and plan your team for fewer customers." : "Order more supplies and plan your team for more customers."
            return order + " Buy nothing big before the season turns."
        case "rivals":
            return f.rivalCount == 0 ? "Build your name while you have the place to yourself."
                : "Watch the biggest first. Answer a lower price with something better, not with a price war you cannot afford."
        case "benchmark":
            return f.items.isEmpty ? "Keep your prices. Look again in a while." : "Move these to the market price, step by step. Then watch your sales for two weeks."
        default:
            guard let first = f.products.first else { return "Look after what you sell now." }
            guard f.products.count > 1 else { return "Add \(first.name.lowercased()) first." }
            return "Add \(first.name.lowercased()) first. Wait with \(f.products[1].name.lowercased()) until \(first.name.lowercased()) sells well."
        }
    }

    private var action: (title: String, go: () -> Void) {
        let id: Int = company.id
        let menu: String = "See \(engine.offerWords(companyID: id).title.lowercased())"
        switch report.optionID {
        case "forecast":
            let goods: Bool = !engine.supplierGoods(companyID: id).isEmpty
            return (goods ? "Open Supplies" : menu, { open(goods ? .suppliers : .salesMarket) })
        case "rivals":
            return ("Open Marketing", { open(.marketing) })
        case "benchmark":
            return (menu, { open(.salesMarket) })
        default:
            guard let first = report.facts?.products.first else { return (menu, { open(.salesMarket) }) }
            return ("Add \(first.name.lowercased())", { add(first.isService) })
        }
    }

    private func open(_ section: CompanySection) {
        close()
        store.openCompany(company.id, section: section)
    }

    @ViewBuilder private func prices(_ f: ResearchFacts) -> some View {
        let range: String = f.low.flatMap { (low: Double) -> String? in
            f.high.map { (high: Double) -> String in "Others: from \(ResearchWords.against(low)) to \(ResearchWords.against(high))." }
        } ?? ""
        headline((abs(f.mine) * 100).rounded() < 1 ? "You are at the market price." : "You are \(ResearchWords.against(f.mine)) market price.", range)
        scale(f)
        if f.items.isEmpty {
            Text("All your items are at their market prices.").mbText(.body)
        } else {
            part("Furthest from the market price")
            ForEach(Array(f.items.prefix(3).enumerated()), id: \.offset) { (_: Int, item: ResearchFacts.Item) in
                HStack(spacing: MB.Space.m) {
                    ProductPicture(keys: ProductArt.keys(company, name: item.name), name: item.name)
                    Text(item.name).mbText(.name).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: MB.Space.s)
                    Text(ResearchWords.against(item.change)).mbText(.rowFigure, color: item.change > 0 ? MB.loss : MB.ink).lineLimit(1)
                }
                .accessibilityElement(children: .combine)
            }
        }
    }

    private func scale(_ f: ResearchFacts) -> some View {
        let span: Double = max(0.2, abs(f.mine) * 1.2, abs(f.low ?? 0) * 1.2, abs(f.high ?? 0) * 1.2)
        let spot: (Double) -> CGFloat = { (x: Double) -> CGFloat in CGFloat((x + span) / (2 * span)) }
        return VStack(spacing: MB.Space.xs) {
            GeometryReader { (g: GeometryProxy) in
                ZStack {
                    Capsule().fill(MB.brass.opacity(0.25)).frame(height: MB.Space.s)
                    if let low = f.low, let high = f.high {
                        Capsule().fill(MB.brass)
                            .frame(width: max(MB.Space.s, g.size.width * (spot(high) - spot(low))), height: MB.Space.s)
                            .position(x: g.size.width * (spot(low) + spot(high)) / 2, y: g.size.height / 2)
                    }
                    Rectangle().fill(MB.ink).frame(width: MB.Stroke.icon, height: MB.Space.l)
                    Circle().fill(MB.ink).frame(width: MB.Space.l, height: MB.Space.l)
                        .position(x: g.size.width * spot(f.mine), y: g.size.height / 2)
                    Text("You").mbText(.bodyStrong)
                        .position(x: g.size.width * spot(f.mine), y: 0)
                }
            }
            .frame(height: MB.Space.xxl)
            .padding(.top, MB.Space.m)
            HStack {
                Text("Cheap").mbText(.caption, color: MB.inkSoft)
                Spacer(minLength: MB.Space.s)
                Text("Market price").mbText(.caption, color: MB.inkSoft)
                Spacer(minLength: MB.Space.s)
                Text("Dear").mbText(.caption, color: MB.inkSoft)
            }
            if f.low != nil { Text("The gold band is what others ask").mbText(.caption, color: MB.inkSoft) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Your prices are \(ResearchWords.against(f.mine))")
    }

    @ViewBuilder private func rivals(_ f: ResearchFacts) -> some View {
        if f.rivalCount == 0 {
            headline("No other player competes with you here right now.")
        } else {
            headline(f.rivalCount == 1 ? "1 player competes with you." : "\(f.rivalCount) players compete with you.",
                     f.rivals.first.map { (r: ResearchFacts.Rival) -> String in "The biggest is \(r.company), run by \(r.owner)." } ?? "")
            part("Their prices against the market")
            ForEach(Array(f.rivals.enumerated()), id: \.offset) { (_: Int, r: ResearchFacts.Rival) in
                HStack(spacing: MB.Space.m) {
                    LogoTile(logoID: "", tradeID: company.type, hue: "", mark: "", size: MBRowMetrics.slot)
                    VStack(alignment: .leading, spacing: MB.Space.xxs) {
                        Text(r.company).mbText(.name).fixedSize(horizontal: false, vertical: true)
                        Text("\(r.owner). \(r.size), \(r.health.lowercased())" + (r.cheap ? ". Selling far below normal prices" : ""))
                            .mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: MB.Space.s)
                    Text(ResearchWords.against(r.change)).mbText(.rowFigure, color: r.change > 0 ? MB.loss : MB.ink).lineLimit(1)
                }
                .accessibilityElement(children: .combine)
            }
            if (f.taken * 100).rounded() >= 1 {
                part("What it costs you")
                Text("Their moves take \(Figures.percent(f.taken, decimals: 0)) of your customers now.").mbText(.body)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    @ViewBuilder private func forecast(_ f: ResearchFacts) -> some View {
        let later: Int = Int((100 * (1 + f.total)).rounded())
        let change: Int = later - 100
        headline(change == 0 ? "About as many customers in 8 weeks."
                    : "\(Figures.percent(Double(abs(change)) / 100, decimals: 0)) \(change > 0 ? "more" : "fewer") customers in 8 weeks.",
                 "For every 100 customers now, \(later) will come.")
        bar("Now", 100, most: max(100, later), color: MB.brass)
        bar("In 8 weeks", later, most: max(100, later), color: change < 0 ? MB.loss : MB.gain)
        part("Why")
        reason("Season", "The time of year", f.season)
        reason("Economy", f.economy > 0.005 ? "People have a little more to spend" : f.economy < -0.005 ? "People have a little less to spend" : "About the same", f.economy)
        if (f.takenNow * 100).rounded() >= 1 || (f.takenLater * 100).rounded() >= 1 {
            reason("Others", "They take \(Figures.percent(f.takenNow, decimals: 0)) now, \(Figures.percent(f.takenLater, decimals: 0)) in 8 weeks", f.pressure)
        }
    }

    private func bar(_ label: String, _ value: Int, most: Int, color: Color) -> some View {
        HStack(spacing: MB.Space.s) {
            Text(label).mbText(.caption, color: MB.inkSoft).frame(width: 80, alignment: .leading)
            GeometryReader { (g: GeometryProxy) in
                RoundedRectangle(cornerRadius: MB.Radius.control, style: .continuous).fill(color)
                    .frame(width: g.size.width * CGFloat(max(0, value)) / CGFloat(max(1, most)))
            }
            .frame(height: MB.Space.xl)
            Text("\(value)").mbText(.rowFigure).monospacedDigit()
        }
        .accessibilityElement(children: .combine)
    }

    private func reason(_ title: String, _ detail: String, _ change: Double) -> some View {
        HStack(spacing: MB.Space.s) {
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text(title).mbText(.name)
                Text(detail).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: MB.Space.s)
            Text(ResearchWords.signed(change)).mbText(.rowFigure, color: change < -0.005 ? MB.loss : MB.gain)
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private func product(_ f: ResearchFacts) -> some View {
        let cur: Currency = engine.currency(for: company)
        if let first = f.products.first {
            HStack(spacing: MB.Space.l) {
                ProductPicture(keys: ProductArt.keys(company, name: first.name), name: first.name, size: 120)
                headline("\(first.name) would earn you the most.")
            }
            CompanyFacts(facts: [CompanyFact(value: "About \(cur.amount(first.profit))", label: "more profit a week", tone: MB.gain),
                                 CompanyFact(value: "At once", label: "it can go on sale")])
            if f.products.count > 1 {
                let next: ResearchFacts.Product = f.products[1]
                part("Next best")
                HStack(spacing: MB.Space.m) {
                    ProductPicture(keys: ProductArt.keys(company, name: next.name), name: next.name)
                    VStack(alignment: .leading, spacing: MB.Space.xxs) {
                        Text(next.name).mbText(.name).fixedSize(horizontal: false, vertical: true)
                        Text("On sale at once").mbText(.caption, color: MB.inkSoft)
                    }
                    Spacer(minLength: MB.Space.s)
                    Text("\(cur.amount(next.profit)) a week").mbText(.rowFigure, color: MB.gain).lineLimit(1).minimumScaleFactor(0.7)
                }
                .accessibilityElement(children: .combine)
            }
        } else {
            headline("Nothing new to add.", "You already sell what fits.")
        }
    }
}
