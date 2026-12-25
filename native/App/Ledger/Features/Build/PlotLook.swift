import SwiftUI
import GameCore
import Countries
import Property
import Simulation
import Businesses

enum PlotArt {
    static func narrow(_ e: GameEngine, plot: AssetRef) -> Bool { e.cityPlace(of: plot)?.area == .oldTown }

    static func polygon(id: String, squareMetres: Double, narrow: Bool) -> [PlotPoint] {
        let side: Double = max(squareMetres, 60).squareRoot()
        return CityMapScene.lotShape(id, narrow: narrow).map { PlotPoint(x: $0.0 * side, y: $0.1 * side) }
    }

    static func footprint(left: Int, right: Int, in polygon: [PlotPoint]) -> [PlotPoint] {
        let xs: [Double] = polygon.map(\.x), ys: [Double] = polygon.map(\.y)
        let midX: Double = ((xs.min() ?? 0) + (xs.max() ?? 0)) / 2, midY: Double = ((ys.min() ?? 0) + (ys.max() ?? 0)) / 2
        let halfX: Double = Double(left) * BuildingComposer.bayMetres / 2, halfY: Double = Double(right) * BuildingComposer.bayMetres / 2
        return [PlotPoint(x: midX - halfX, y: midY - halfY), PlotPoint(x: midX + halfX, y: midY - halfY),
                PlotPoint(x: midX + halfX, y: midY + halfY), PlotPoint(x: midX - halfX, y: midY + halfY)]
    }
}

struct PlotToDress: Identifiable, Equatable {
    var plot: AssetRef
    var id: Int { plot.id }
}

struct PlotBuilding: Equatable, Sendable {
    var art: ArtShape
    var left: Int
    var right: Int
}

struct PlotPicture: View {
    var polygon: [PlotPoint]
    var pieces: [PremisesLookItem]
    var seed: String
    var building: PlotBuilding? = nil
    var logoCompany: Company? = nil
    var height: CGFloat
    @Environment(GameStore.self) private var store
    @State private var images: [String: CGImage] = [:]

    private struct Placed {
        var file: String
        var rect: CGRect
        var depth: Double
        var sign: Bool
    }

    private var footprint: [PlotPoint] { building.map { PlotArt.footprint(left: $0.left, right: $0.right, in: polygon) } ?? [] }

    private func screen(_ p: PlotPoint) -> CGPoint { CGPoint(x: (p.x - p.y) * 10, y: (p.x + p.y) * 5) }

    private var placed: [Placed] {
        let tiles: [String: TileSprite] = BuildingComposer.bundled.map { PremisesArt.composer($0).set.nature } ?? [:]
        let spots: [PlotSpot] = PlotLayout.place(polygon: polygon, pieces: pieces, seed: seed, footprint: footprint)
        var made: [Placed] = spots.compactMap { (spot: PlotSpot) -> Placed? in
            guard let tile = tiles[spot.tile], tile.size.count == 2, tile.anchor.count == 2 else { return nil }
            let scale: Double = spot.tile.hasPrefix("tree.") ? 0.6 : spot.tile.hasPrefix("street.") ? 0.45 : 1
            let at: CGPoint = screen(PlotPoint(x: spot.x, y: spot.y))
            return Placed(file: tile.name(tone: 0), rect: CGRect(x: at.x - tile.anchor[0] * scale, y: at.y - tile.anchor[1] * scale,
                                                                 width: tile.size[0] * scale, height: tile.size[1] * scale),
                          depth: spot.x + spot.y, sign: spot.tile == "look.board")
        }
        if let building, let front = footprint.dropFirst(2).first {
            let at: CGPoint = screen(front)
            made += building.art.parts.filter { !$0.file.isEmpty }.map { (part: ArtPart) -> Placed in
                Placed(file: part.file, rect: CGRect(x: at.x + part.x - building.art.anchorX, y: at.y + part.y - building.art.anchorY,
                                                     width: part.width, height: part.height),
                       depth: front.x + front.y - 1, sign: false)
            }
        }
        return made.enumerated().sorted { ($0.element.depth, $0.offset) < ($1.element.depth, $1.offset) }.map(\.element)
    }

    var body: some View {
        let things: [Placed] = placed
        let corners: [CGPoint] = polygon.map(screen)
        let bounds: CGRect = things.reduce(corners.reduce(CGRect.null) { $0.union(CGRect(origin: $1, size: .zero)) }) { $0.union($1.rect) }
        GeometryReader { proxy in
            let share: Double = min(proxy.size.width / max(bounds.width, 1), proxy.size.height / max(bounds.height, 1))
            let left: Double = (proxy.size.width - bounds.width * share) / 2 - bounds.minX * share
            let top: Double = (proxy.size.height - bounds.height * share) / 2 - bounds.minY * share
            ZStack(alignment: .topLeading) {
                Canvas { context, _ in
                    context.translateBy(x: left, y: top)
                    context.scaleBy(x: share, y: share)
                    ground(context, corners)
                    for thing in things {
                        guard let image = images[thing.file] else { continue }
                        context.draw(Image(decorative: image, scale: 1), in: thing.rect)
                    }
                }
                if let company = logoCompany, let engine = store.engine, let sign = things.first(where: { $0.sign }) {
                    let style: (theme: String, badge: String) = engine.companyStyle(companyID: company.id)
                    LogoTile(logoID: engine.companyLogoID(companyID: company.id), tradeID: company.type, hue: style.theme, mark: style.badge,
                             size: sign.rect.width * share * 0.8, still: true)
                        .position(x: left + sign.rect.midX * share, y: top + sign.rect.midY * share)
                }
            }
        }
        .frame(height: height)
        .task(id: things.map(\.file)) {
            let files: [String] = Array(Set(things.map(\.file)))
            images = await Task.detached { () -> [String: CGImage] in
                var found: [String: CGImage] = [:]
                for file in files { found[file] = SpriteShelf.shared.tile(file) }
                return found
            }.value
        }
        .accessibilityHidden(true)
    }

    private func ground(_ context: GraphicsContext, _ corners: [CGPoint]) {
        var shape = Path()
        shape.addLines(corners)
        shape.closeSubpath()
        let lawn: String = pieces.first { $0.slot == .lawn }?.id ?? ""
        let base: UInt32 = lawn == "lawn.meadow" ? CityLandTones.meadow[0] : lawn == "lawn.mown" ? CityMapTones.mown : CityLandTones.lawn
        context.fill(shape, with: .color(Color(cgColor: CityMapTones.colour(base))))
        guard lawn == "lawn.meadow" || lawn == "lawn.flowering" else { return }
        let tufts: [UInt32] = lawn == "lawn.meadow" ? CityLandTones.meadow : CityLandTones.flower
        let dots: [PremisesLookItem] = PremisesLooks.item("plants.boxes").map { [$0] } ?? []
        for turn in 0..<6 {
            for (index, spot) in PlotLayout.place(polygon: polygon, pieces: dots, seed: "\(seed).tuft.\(turn)").enumerated() {
                let at: CGPoint = screen(PlotPoint(x: spot.x, y: spot.y))
                context.fill(Path(ellipseIn: CGRect(x: at.x - 4, y: at.y - 2, width: 8, height: 4)),
                             with: .color(Color(cgColor: CityMapTones.colour(tufts[(turn + index) % tufts.count]))))
            }
        }
    }
}

enum PlotLookTab: String, CaseIterable, Hashable {
    case lawn = "Lawn", trees = "Trees", flowers = "Flowers", fence = "Fence", benches = "Benches", sign = "Sign"

    var slots: [PremisesLookSlot] {
        switch self {
        case .lawn: return [.lawn]
        case .trees: return [.trees]
        case .flowers: return [.plants]
        case .fence: return [.fence]
        case .benches: return [.tables, .lights]
        case .sign: return [.sign]
        }
    }
}

enum PlotLookText {
    static let looks = "Looks only. It earns nothing."
    static let noRoom = "No room"
    static let none = "None"
    static let notYours = "This plot is no longer yours."

    static func line(_ choice: PremisesLookChoice, fits: Bool, currency: Currency) -> String {
        if choice.chosen && !fits { return noRoom }
        return choice.owned ? "Yours" : currency.compact(choice.price)
    }
}

struct PlotLookSummary: ScreenSummary {
    var read: PlotLookRead?
    var polygon: [PlotPoint] = []
    var seed = ""
    var area: CityArea = .suburbs
    var building: PlotBuilding?
    var logo: Company?
    var cash: Double = 0

    static func make(_ e: GameEngine, plot: AssetRef) -> PlotLookSummary {
        var s = PlotLookSummary()
        guard let read = e.plotLookRead(plot: plot) else { return s }
        s.read = read
        s.seed = read.placeID ?? "plot.\(plot.id)"
        s.area = e.cityPlace(of: plot)?.area ?? .suburbs
        s.polygon = PlotArt.polygon(id: s.seed, squareMetres: read.squareMetres, narrow: PlotArt.narrow(e, plot: plot))
        s.cash = e.state.cash
        s.logo = e.state.companies.first { $0.status == .open }
        if plot.kind == .building, let built = e.buildBuilding(plot.id), let composer = BuildingComposer.bundled {
            let country: String = String(s.seed.split(separator: ".").first ?? Substring(e.state.homeCountryCode))
            let request = BuildingRequest(country: country, style: e.buildStyle(of: plot)?.style, floors: max(built.floors, 1),
                                          floorM2: Int(read.squareMetres * Double(max(built.floors, 1)) / 2), side: 2, seed: CityHash.text(s.seed))
            let size = composer.footprint(floorM2: request.floorM2, floors: request.floors, side: request.side, seed: request.seed)
            s.building = PlotBuilding(art: composer.building(request, look: composer.look(request, near: [])), left: size.left, right: size.right)
        }
        return s
    }
}

struct PlotLookPage: View {
    @Environment(GameStore.self) private var store
    var plot: AssetRef

    @State private var tab: PlotLookTab = .lawn
    @State private var picked: String?
    @State private var pickedSlot: PremisesLookSlot?

    var body: some View {
        let target: AssetRef = plot
        let s: PlotLookSummary? = store.summary("plotLook.\(plot.kind.rawValue).\(plot.id)") { PlotLookSummary.make($0, plot: target) }
        if let s, let read = s.read {
            content(s, read)
        } else {
            MBEmptyState.nothingYet(title: PlotLookText.notYours)
        }
    }

    private func pieces(_ s: PlotLookSummary, _ read: PlotLookRead, slot: PremisesLookSlot?, item: String?) -> [PremisesLookItem] {
        var look: PremisesLook = read.look
        if let slot { look.chosen[slot.rawValue] = item }
        look.ready = [:]
        return PlotDressing.shown(look: look, week: 0, area: s.area)
    }

    private func picture(_ s: PlotLookSummary, _ shown: [PremisesLookItem], height: CGFloat) -> PlotPicture {
        PlotPicture(polygon: s.polygon, pieces: shown, seed: s.seed, building: s.building, logoCompany: s.logo, height: height)
    }

    private func content(_ s: PlotLookSummary, _ read: PlotLookRead) -> some View {
        let slots: [PremisesLookSlot] = tab.slots
        let list: [PremisesLookChoice] = read.choices.filter { slots.contains($0.item.slot) }
        let slot: PremisesLookSlot = pickedSlot.flatMap { slots.contains($0) ? $0 : nil } ?? slots[0]
        let chosen: String = read.look.chosen[slot.rawValue] ?? ""
        let selected: String = picked ?? chosen
        let choice: PremisesLookChoice? = list.first { $0.id == selected }
        let shown: [PremisesLookItem] = pieces(s, read, slot: slot, item: selected.isEmpty ? nil : selected)
        let fits: Set<String> = Set(PlotLayout.place(polygon: s.polygon, pieces: shown, seed: s.seed,
                                                     footprint: s.building.map { PlotArt.footprint(left: $0.left, right: $0.right, in: s.polygon) } ?? []).map(\.item))
        let owned: Bool = choice?.owned ?? true
        let short: Bool = !owned && s.cash < (choice?.price ?? 0)
        return VStack(spacing: MB.Space.l) {
            picture(s, shown, height: 260)
            Text(PlotLookText.looks).mbText(.caption, color: MB.inkSoft)
            MBSegmented(selection: $tab, items: PlotLookTab.allCases, title: { (t: PlotLookTab) -> String in t.rawValue }, label: "Dress your plot",
                        identifier: { (t: PlotLookTab) -> String in "plot-look-" + t.rawValue.lowercased() })
            ScrollView(.horizontal) {
                LazyHStack(alignment: .top, spacing: MB.Space.m) {
                    ForEach(list) { (c: PremisesLookChoice) in
                        LookChoiceTile(title: c.item.name, line: PlotLookText.line(c, fits: c.item.art == nil || fits.contains(c.id) || !c.chosen, currency: read.currency),
                                       on: selected == c.id, identifier: "plot-look-item-" + c.id, action: {
                            pickedSlot = c.item.slot
                            picked = c.id
                        }) { picture(s, pieces(s, read, slot: c.item.slot, item: c.id), height: 80) }
                    }
                    if tab != .lawn {
                        LookChoiceTile(title: PlotLookText.none, line: "Free", on: selected.isEmpty, identifier: "plot-look-item-none", action: {
                            picked = ""
                        }) { picture(s, pieces(s, read, slot: slot, item: nil), height: 80) }
                    }
                }
                .padding(.vertical, MB.Space.xxs)
            }
            .scrollIndicators(.hidden)
            if short { Text("Not enough cash.").mbText(.caption, color: MB.caution) }
            HStack(spacing: MB.Space.m) {
                Button("Undo") { picked = nil }
                    .buttonStyle(MBSecondaryButtonStyle(size: .large))
                    .disabled(selected == chosen)
                    .accessibilityIdentifier("plot-look-undo")
                Button(owned ? "Use it" : "Buy for \(read.currency.compact(choice?.price ?? 0))") { take(slot: slot, choice: choice) }
                    .buttonStyle(MBPrimaryButtonStyle())
                    .disabled(selected == chosen || short)
                    .accessibilityIdentifier("plot-look-buy")
            }
        }
        .onChange(of: tab) { _, _ in
            picked = nil
            pickedSlot = nil
        }
    }

    private func take(slot: PremisesLookSlot, choice: PremisesLookChoice?) {
        let target: AssetRef = plot
        if let itemID = choice?.id {
            _ = store.act { (e: inout GameEngine) -> SettingResult in e.usePlotLook(plot: target, itemID: itemID) }
        } else {
            _ = store.act { (e: inout GameEngine) -> SettingResult in e.clearPlotLook(plot: target, slot: slot) }
        }
        picked = nil
    }
}
