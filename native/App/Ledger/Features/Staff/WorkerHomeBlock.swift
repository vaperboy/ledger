import SwiftUI
import UIKit
import GameCore
import Countries
import Property
import Simulation

struct WorkerHomeSummary: ScreenSummary {
    var row: CityStaffHomeRow?
    var flats: [CityStaffFlat] = []
    var workPlace: String?
    var flatMinutes: Int?
    var wage = 0.0
    var metres = 0
    var best: CityStaffBest?
    var rentWas: Double?
    var face: MBArtKey?
    var firstName = ""

    static func make(_ e: GameEngine, companyID: Int, employeeID: Int) -> WorkerHomeSummary {
        var out = WorkerHomeSummary()
        out.row = e.cityStaffHomeRows(companyID: companyID).first { $0.staffID == employeeID }
        guard let row = out.row else { return out }
        out.flats = e.cityStaffFlats(companyID: companyID).filter { $0.taken < $0.room }
        out.firstName = HireWords.first(row.name)
        out.face = e.state.people[employeeID]?.faceKey.map { MBArtKey.face($0) }
        out.best = e.cityStaffBest(companyID: companyID, staffID: employeeID)
        if let i = e.state.companyIndex(companyID) { out.rentWas = e.state[staffAt: i].first { $0.id == employeeID }?.homeRentWas }
        out.wage = e.workerProfile(companyID: companyID, employeeID: employeeID)?.monthlyWage ?? 0
        out.workPlace = e.state.premisesRecord(ofBusiness: companyID).flatMap { e.state.cityPlaceID(of: $0.ref) }
        if let work = out.workPlace {
            let parts: [String] = work.split(separator: ".").map(String.init)
            if parts.count > 2, let read = e.cityMap(cityID: parts[1], countryCode: parts[0]) {
                let map: CityNeighbourhood = read.neighbourhood()
                out.metres = map.metres(row.home.placeID, work) ?? 0
                if let flat = out.flats.first, let distance = map.metres(flat.placeID, work) { out.flatMinutes = CityStaffHomes.minutes(distance: distance) }
            }
        }
        return out
    }

    var asked: Double { wage * (1 + Double(row?.home.askPercent ?? 0) / 100) }

    var status: String {
        guard let row else { return "" }
        if row.home.looksElsewhere { return "Looking for a job closer to home" }
        if row.home.askPercent > 0 { return "Asks for more pay because of where they live" }
        return row.home.staffFlat ? "Lives in your flat" : "Happy with where they live"
    }

    var travel: String {
        let minutes: String = "\(row?.home.minutes ?? 0) min"
        if metres <= 0 { return minutes }
        if metres < 1000 { return minutes + ", \(metres) m" }
        return minutes + ", " + NumberStyle.home.number(Double(metres) / 1000, decimals: 1) + " km"
    }
}

extension GameStore {
    func workerHomeSummary(companyID: Int, employeeID: Int) -> WorkerHomeSummary? {
        summary("worker.home.\(companyID).\(employeeID)") { (e: GameEngine) -> WorkerHomeSummary in
            WorkerHomeSummary.make(e, companyID: companyID, employeeID: employeeID)
        }
    }
}

struct WorkerHomeBlock: View {
    var companyID: Int
    var employeeID: Int
    var open: () -> Void
    @Environment(GameStore.self) private var store

    var body: some View {
        if let held = store.workerHomeSummary(companyID: companyID, employeeID: employeeID), let row = held.row {
            MBRowStack {
                Button { MBHaptics.play(.tick); open() } label: {
                    MBRow(title: "Home: \(row.address)", subtitle: "\(held.travel) to work. \(held.status).", chevron: true,
                          leading: { MBIconView(.homes, size: MB.Icon.m, color: row.home.askPercent > 0 ? MB.caution : MB.brass) },
                          trailing: { EmptyView() })
                }
                .buttonStyle(MBRowButtonStyle())
                .accessibilityIdentifier("worker-home")
            }
        }
    }
}

struct WorkerHomePage: View {
    enum Choice: Hashable { case flat, pay, no }

    var companyID: Int
    var employeeID: Int
    @Environment(GameStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var choice: Choice?

    var body: some View {
        let held: WorkerHomeSummary? = store.workerHomeSummary(companyID: companyID, employeeID: employeeID)
        let company: Company? = store.engine?.state.company(companyID)
        MBScroll {
            if let held, let row = held.row, let company, let currency = store.engine?.currency(for: company) {
                VStack(alignment: .leading, spacing: MB.Space.l) {
                    head(held, row: row)
                    if let work = held.workPlace {
                        CityRouteMap(key: CityKey(countryCode: company.countryCode, cityID: company.cityID), home: row.home.placeID, work: work,
                                     homeTag: held.firstName, travel: held.travel)
                    }
                    figures(held, row: row, currency: currency)
                    if row.home.askPercent > 0 {
                        speech(row.home.reason == .rent ? "My rent takes too much of my pay." : "I have a long way to work.")
                    }
                    options(held, row: row, currency: currency)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                Text("Where they live shows once this business is on the city map.").mbText(.body, color: MB.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .mbScreen(title: "Team", subtitle: company?.name ?? "")
        .accessibilityIdentifier("worker-home-page")
    }

    private func head(_ held: WorkerHomeSummary, row: CityStaffHomeRow) -> some View {
        HStack(spacing: MB.Space.l) {
            CityFace(art: held.face, name: row.name, size: .l)
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text(row.name).mbText(.pageTitle).fixedSize(horizontal: false, vertical: true)
                Text(held.status).mbText(.body, color: row.home.askPercent > 0 ? MB.loss : MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }

    private func figures(_ held: WorkerHomeSummary, row: CityStaffHomeRow, currency: Currency) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: MB.Space.m) { figureList(held, row: row, currency: currency) }
            VStack(alignment: .leading, spacing: MB.Space.m) { figureList(held, row: row, currency: currency) }
        }
    }

    @ViewBuilder private func figureList(_ held: WorkerHomeSummary, row: CityStaffHomeRow, currency: Currency) -> some View {
        figure(currency.compact(held.wage), "pay a month")
        figure(row.home.staffFlat ? "Your flat" : currency.compact(row.home.rent), row.home.staffFlat ? "no rent" : rentWords(row.home.rent, was: held.rentWas, currency: currency))
        if row.home.askPercent > 0 { figure(currency.compact(held.asked), "they now ask") }
    }

    private func rentWords(_ rent: Double, was: Double?, currency: Currency) -> String {
        guard let was, abs(rent - was) >= 1 else { return "their rent" }
        return "their rent, \(rent > was ? "up" : "down") \(currency.compact(abs(rent - was)))"
    }

    private func figure(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            Text(value).mbText(.pageTitle).lineLimit(1).minimumScaleFactor(0.6)
            Text(label).mbText(.caption, color: MB.inkSoft)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func speech(_ text: String) -> some View {
        Text(text).mbText(.body, color: MB.ink).fixedSize(horizontal: false, vertical: true)
            .padding(MB.Space.l)
            .frame(maxWidth: .infinity, alignment: .leading)
            .mbCard()
    }

    @ViewBuilder private func options(_ held: WorkerHomeSummary, row: CityStaffHomeRow, currency: Currency) -> some View {
        let picked: Choice? = choice ?? (row.home.staffFlat ? nil : !held.flats.isEmpty ? .flat : row.home.askPercent > 0 ? .pay : nil)
        MBRowStack {
            if !row.home.staffFlat, let flat = held.flats.first {
                option(.flat, picked: picked, icon: .homes, title: "Offer your staff flat",
                       note: flat.address + (held.flatMinutes.map { ", \($0) min to work" } ?? "") + ", no rent", best: held.best == .flat)
            }
            if row.home.askPercent > 0 {
                option(.pay, picked: picked, icon: .tag, title: "Pay \(currency.compact(held.asked))",
                       note: "\(currency.compact(held.asked - held.wage)) more every month", best: held.best == .pay)
                option(.no, picked: picked, icon: .back, title: "Say no", note: row.home.looksElsewhere ? "They may leave" : "Nothing changes for now")
            }
        }
        if held.flats.isEmpty && !row.home.staffFlat {
            Text("Own a home in this city to offer a staff flat.").mbText(.caption, color: MB.inkSoft)
        }
        if row.home.staffFlat {
            Button("Move out of your flat") { move(nil) }
                .buttonStyle(MBQuietButtonStyle(textOnly: true))
                .accessibilityIdentifier("worker-flat-out")
        }
        if let picked {
            Button(picked == .flat ? "Offer the flat" : picked == .pay ? "Talk about pay" : "Say no") { act(picked, held: held) }
                .buttonStyle(MBPrimaryButtonStyle())
                .accessibilityIdentifier("worker-home-act")
        }
    }

    private func option(_ value: Choice, picked: Choice?, icon: MBIcon, title: String, note: String, best: Bool = false) -> some View {
        Button { MBHaptics.play(.select); choice = value } label: {
            MBRow(title: title, subtitle: note,
                  leading: { MBIconView(icon, size: MB.Icon.m, color: MB.brass) },
                  trailing: {
                      HStack(spacing: MB.Space.s) {
                          if best { Text("Best").mbText(.rowFigure, color: MB.gain) }
                          if picked == value { MBIconView(.check, size: MB.Icon.m, color: MB.gain) }
                      }
                  })
        }
        .buttonStyle(MBRowButtonStyle())
        .accessibilityIdentifier(value == .flat ? "worker-home-flat" : value == .pay ? "worker-home-pay" : "worker-home-no")
    }

    private func act(_ picked: Choice, held: WorkerHomeSummary) {
        switch picked {
        case .flat: if let flat = held.flats.first { move(flat.placeID) }
        case .pay: store.push(.contractTalk(companyID, employeeID, .payRise))
        case .no: dismiss()
        }
    }

    private func move(_ placeID: String?) {
        let done: Bool = store.act { (e: inout GameEngine) -> Bool in e.setStaffFlat(companyID: companyID, staffID: employeeID, placeID: placeID) } ?? false
        if done {
            choice = nil
            MBHaptics.play(.outcomeGood)
            store.show(placeID == nil ? "They moved out." : "They moved into your flat.", tone: "good")
        }
    }
}

struct CityRouteMap: View {
    var key: CityKey
    var home: String
    var work: String
    var homeTag: String
    var travel: String
    @Environment(GameStore.self) private var store
    @State private var picture: UIImage?

    private nonisolated static let size = CGSize(width: 354, height: 214)

    var body: some View {
        let held: CityMapSummary? = store.cityMapSummary(key)
        let hour: Int = Calendar.current.component(.hour, from: Date())
        let job: CitySceneJob? = held.flatMap { store.citySceneJob(key, summary: $0, filter: .all, need: nil, hour: hour, layer: nil) }
        Color.clear
            .aspectRatio(Self.size.width / Self.size.height, contentMode: .fit)
            .overlay {
                if let picture {
                    Image(uiImage: picture).resizable().scaledToFill()
                } else {
                    MBLoadingDots(color: MB.inkSoft)
                }
            }
            .overlay(alignment: .topLeading) { tag(homeTag, icon: .homes).padding(MB.Space.l) }
            .overlay(alignment: .bottom) { tag(travel, icon: .truck).padding(MB.Space.m) }
            .clipShape(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Map of the way from home to work, \(travel)")
            .task(id: job?.stamp) {
                await CityShared.shared.load(key)
                var scene: CityMapScene? = CitySceneKeep.scene(key)
                if scene == nil, let job { scene = await CitySceneKeep.refresh(key, job: job) }
                if let scene {
                    let from: String = home
                    let to: String = work
                    picture = await Task.detached(priority: .userInitiated) { CityRouteMap.draw(scene, home: from, work: to) }.value
                }
            }
    }

    private func tag(_ text: String, icon: MBIcon) -> some View {
        HStack(spacing: MB.Space.xs) {
            MBIconView(icon, size: MB.Icon.s, color: MB.ink)
            Text(text).mbText(.bodyStrong, color: MB.ink)
        }
        .padding(.horizontal, MB.Space.l)
        .padding(.vertical, MB.Space.s)
        .mbCard()
    }

    nonisolated static func draw(_ scene: CityMapScene, home: String, work: String) -> UIImage? {
        guard let from = scene.centre(home), let to = scene.centre(work) else { return nil }
        let span: CGFloat = max(abs(from.x - to.x) * 1.4, abs(from.y - to.y) * 1.4 * size.width / size.height, 320)
        let area = CGRect(x: (from.x + to.x) / 2 - span / 2, y: (from.y + to.y) / 2 - span * size.height / size.width / 2,
                          width: span, height: span * size.height / size.width)
        let scale: CGFloat = size.width / span
        return UIGraphicsImageRenderer(size: size).image { (renderer: UIGraphicsImageRendererContext) in
            let context: CGContext = renderer.cgContext
            context.scaleBy(x: scale, y: scale)
            context.translateBy(x: -area.minX, y: -area.minY)
            CityMapPainter(scene: scene, zoom: max(scale, 0.9), clip: area, density: 3).draw(context)
            context.setLineCap(.round)
            context.move(to: from)
            context.addQuadCurve(to: to, control: CGPoint(x: (from.x + to.x) / 2, y: (from.y + to.y) / 2 + abs(to.x - from.x) * 0.15))
            context.setStrokeColor(UIColor.white.cgColor)
            context.setLineWidth(7 / scale)
            context.strokePath()
            context.move(to: from)
            context.addQuadCurve(to: to, control: CGPoint(x: (from.x + to.x) / 2, y: (from.y + to.y) / 2 + abs(to.x - from.x) * 0.15))
            context.setStrokeColor(CityMapTones.colour(CityMapTones.ink))
            context.setLineDash(phase: 0, lengths: [8 / scale, 6 / scale])
            context.setLineWidth(3.5 / scale)
            context.strokePath()
        }
    }
}
