import SwiftUI
import GameCore
import Property
import Simulation
import Businesses

enum PlaceLooks {
    static func art(_ e: GameEngine, ref: AssetRef, country: String, side: Int? = nil) -> ArtShape? {
        guard let composer = BuildingComposer.bundled, let shown = e.premisesLook(of: ref), let company = e.state.holdings.record(ref)?.usedBy,
              var base = PremisesArt.base(e, companyID: company, building: ref, country: country) else { return nil }
        if let side { base.request.side = side }
        return PremisesArt.shape(base, shown: shown, composer: composer, month: GameCalendar.month(week: e.state.week))
    }

    static func wear(_ stage: HomeFlipStage) -> Double {
        switch stage {
        case .worn: return 1
        case .working: return 0.5
        case .finished: return 0
        }
    }
}

enum PlacePictureKey: Hashable, Sendable {
    case city(String)
    case asset(AssetRef)
    case offer(String)
    case company(Int)
    case premises(Int)
    case look(AssetRef)

    var text: String {
        switch self {
        case .city(let id): return "city." + id
        case .asset(let ref): return "asset.\(ref.kind.rawValue).\(ref.id)"
        case .offer(let id): return "offer." + id
        case .company(let id): return "company.\(id)"
        case .premises(let id): return "premises.\(id)"
        case .look(let ref): return "look.\(ref.kind.rawValue).\(ref.id)"
        }
    }
}

@MainActor enum PlaceArtKeep {
    private static var held: [String: (stamp: String, work: Task<[String: ArtShape], Never>)] = [:]

    static func arts(_ store: GameStore, key: CityKey) async -> [String: ArtShape] {
        guard let read = await store.cityMapReady(key)?.read, let engine = store.engine else { return [:] }
        let stamp = "\(engine.state.week).\(CityShared.shared.revision).\(read.places.filter { $0.status == .mine }.count)"
        if let last = held[key.text], last.stamp == stamp { return await last.work.value }
        let places: [CityPlaceRead] = read.places
        let work: Task<[String: ArtShape], Never> = Task.detached(priority: .userInitiated) { () -> [String: ArtShape] in
            let plan = CityMapScene.plan(places)
            return CityMapScene.arts(CityMapScene.ordered(places, plan: plan), plan: plan) { (read: CityPlaceRead, slot: ArtSlot) -> ArtShape? in
                CityMapPictures.art(read, slot: slot, engine: engine)
            }
        }
        if held.count >= 3 { held = [:] }
        held[key.text] = (stamp: stamp, work: work)
        return await work.value
    }
}

extension GameStore {
    private func lookArt(_ ref: AssetRef, country: String) -> ArtShape? {
        memo("placelook.\(ref.kind.rawValue).\(ref.id).\(country)") { PlaceLooks.art($0, ref: ref, country: country) } ?? nil
    }

    func placeArt(_ key: PlacePictureKey) async -> ArtShape? {
        guard let engine else { return nil }
        switch key {
        case .city(let placeID):
            let parts: [String] = placeID.split(separator: ".").map(String.init)
            guard parts.count > 2 else { return nil }
            return await PlaceArtKeep.arts(self, key: CityKey(countryCode: parts[0], cityID: parts[1]))[placeID]
        case .asset(let ref):
            if let placeID = engine.state.cityPlaceID(of: ref) { return await placeArt(.city(placeID)) }
            guard ref.kind == .building, engine.home(buildingID: ref.id) == nil, let built = engine.buildBuilding(ref.id) else { return nil }
            return buildingPicture(ref, kind: built.kind, floors: built.floors)
        case .offer(let id):
            if id.hasPrefix("city:") { return await placeArt(.city(String(id.dropFirst(5)))) }
            guard let number = Int(id), let ref = engine.state.marketAsset(listingID: number) else { return nil }
            return await placeArt(.asset(ref))
        case .company(let id):
            guard let record = engine.state.premisesRecord(ofBusiness: id), engine.premisesLook(of: record.ref) != nil else { return nil }
            return lookArt(record.ref, country: engine.state.company(id)?.countryCode ?? "")
        case .look(let ref):
            return lookArt(ref, country: engine.buildStyle(of: ref)?.country ?? "")
        case .premises(let id):
            guard let record = engine.state.premisesRecord(ofBusiness: id) else { return nil }
            return await placeArt(.asset(record.ref))
        }
    }
}

struct PlaceArtLayer<Fallback: View>: View {
    var key: PlacePictureKey?
    @ViewBuilder var fallback: () -> Fallback
    @Environment(GameStore.self) private var store
    @Environment(\.mbPalette) private var palette
    @Environment(\.displayScale) private var scale
    @State private var image: CGImage?
    @State private var box: CGSize = .zero

    private var taskID: String {
        let week: Int = store.engine?.state.week ?? 0
        return "\(key?.text ?? "-").\(week).\(CityShared.shared.revision).\(Int(box.width))x\(Int(box.height))"
    }

    static func pixels(width: Double, height: Double, box: CGSize, scale: CGFloat) -> Int {
        let fitted: CGFloat = width > 0 ? min(box.height, box.width * CGFloat(height / width)) : box.height
        return BuildingPicture.pixels(width: width * 2, height: height * 2, shown: fitted, scale: scale)
    }

    var body: some View {
        ZStack {
            if let image {
                palette.look.well
                Image(decorative: image, scale: 1).resizable().scaledToFit().padding(MB.Space.xxs)
                    .accessibilityHidden(true)
            } else {
                fallback()
            }
        }
        .onGeometryChange(for: CGSize.self) { (g: GeometryProxy) -> CGSize in g.size } action: { (now: CGSize) in box = now }
        .task(id: taskID) {
            guard box.width > 0, box.height > 0 else { return }
            guard let key, let art = await store.placeArt(key) else {
                if !Task.isCancelled { image = nil }
                return
            }
            let pixels: Int = Self.pixels(width: art.width, height: art.height, box: box, scale: scale)
            if let held = SpriteShelf.shared.held(art, pixels: pixels) {
                image = held
                return
            }
            let made: CGImage? = await Task.detached { SpriteShelf.shared.image(art, pixels: pixels) }.value
            if !Task.isCancelled, let made { image = made }
        }
    }
}
