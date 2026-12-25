import SwiftUI
import GameCore
import Countries
import Simulation

struct HomeCarsOverlay: View {
    let styles: [CarStyle]
    let boxes: [HomeCarBox]

    var body: some View {
        GeometryReader { (geo: GeometryProxy) in
            ZStack(alignment: .topLeading) {
                ForEach(boxes) { (box: HomeCarBox) in
                    MBFloorShadow(corners: box.shadow.map { (c: [Double]) in CGPoint(x: geo.size.width * c[0], y: geo.size.height * c[1]) }, softness: geo.size.width * box.shadowBlur)
                }
                ForEach(boxes) { (box: HomeCarBox) in
                    let frame = CGSize(width: geo.size.width * box.width, height: geo.size.height * box.height)
                    ArtImage(source: HomePictures.car(styles[box.index]), size: frame, contentMode: .fit, shape: .rounded(0)) { Color.clear }
                        .offset(x: geo.size.width * box.x, y: geo.size.height * box.y)
                }
            }
        }
    }
}

struct HomeCarRow: View {
    let cars: [HomeCar]
    static let pointsPerMetre: Double = 18
    @ScaledMetric(relativeTo: .caption) private var textWidth: CGFloat = 112

    var body: some View {
        MBHScroll {
            ForEach(cars) { (car: HomeCar) in
                let width: Double = (HomeArt.carMetresWide(car.style, angle: .sw) ?? 0) * Self.pointsPerMetre
                let height: Double = width / (HomeArt.aspect(HomeArt.carKey(car.style, angle: .sw)) ?? 1.5)
                VStack(spacing: MB.Space.xs) {
                    ArtImage(source: HomePictures.car(car.style), size: CGSize(width: width, height: height), contentMode: .fit, shape: .rounded(0)) { Color.clear }
                        .accessibilityHidden(true)
                    Text(car.title).mbText(.caption, color: MB.ink)
                    Text(car.onDrive ? "On the drive" : "In the garage").mbText(.caption, color: MB.inkSoft)
                }
                .multilineTextAlignment(.center)
                .frame(width: max(width, min(textWidth, 240)))
                .accessibilityElement(children: .combine)
            }
        }
    }
}

struct HomeGaragePicture: View {
    let look: GarageLook
    let styles: [CarStyle]
    var names: [String] = []

    var body: some View {
        let key: String = "garage." + look.rawValue
        let shown: [CarStyle] = Array(styles.prefix(HomeArt.data.garage.bays.count))
        HomePhoto(source: HomePictures.art(key), scene: .room, ratio: HomeArt.aspect(key) ?? 1.3)
            .overlay { HomeCarsOverlay(styles: shown, boxes: HomeArt.placeInGarage(shown)) }
            .accessibilityElement()
            .accessibilityLabel(names.isEmpty ? "\(look.title) garage, empty" : "\(look.title) garage: " + names.joined(separator: ", "))
    }
}

struct HomeTag: Identifiable, Equatable {
    var id: String
    var title: String
    var x: Double
    var y: Double
}

struct HomeTaggedPhoto: View {
    let design: String
    let tags: [HomeTag]
    var cars: [HomeCar] = []
    let open: (String) -> Void
    @Environment(\.mbPalette) private var palette

    var body: some View {
        HomePhoto(source: HomePictures.photo(design: design), ratio: HomeArt.photoAspect(design: design) ?? 1, fills: true)
            .overlay {
                HomeCarsOverlay(styles: cars.map(\.style), boxes: HomeArt.placeOnPhoto(cars.map(\.style), design: design))
                    .accessibilityElement()
                    .accessibilityLabel(cars.isEmpty ? "The drive is empty" : "On the drive: " + cars.map(\.title).joined(separator: ", "))
                    .allowsHitTesting(false)
            }
            .overlay {
                GeometryReader { (geo: GeometryProxy) in
                    ForEach(tags) { (tag: HomeTag) in
                        Button { open(tag.id) } label: {
                            Text(tag.title)
                                .mbText(.micro, color: MB.ink)
                                .dynamicTypeSize(...DynamicTypeSize.xxLarge)
                                .padding(.horizontal, MB.Space.s)
                                .padding(.vertical, MB.Space.xs)
                                .background(Capsule().fill(palette.ground))
                                .frame(minWidth: MB.Space.touch, minHeight: MB.Space.touch)
                        }
                        .buttonStyle(MBPressStyle())
                        .position(x: min(max(geo.size.width * tag.x, MB.Space.touch), geo.size.width - MB.Space.touch), y: geo.size.height * tag.y)
                        .accessibilityIdentifier("house-tag-" + tag.id)
                    }
                }
            }
    }
}

struct HomeChoiceCard<Picture: View>: View {
    let title: String
    let detail: String
    var selected = false
    let action: () -> Void
    @ViewBuilder var picture: () -> Picture
    @Environment(\.mbPalette) private var palette
    @ScaledMetric(relativeTo: .caption) private var scaledWidth: CGFloat = 112
    private var width: CGFloat { min(scaledWidth, 220) }

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                picture()
                    .frame(width: width, height: width * 0.82)
                    .background(palette.look.well)
                    .clipShape(RoundedRectangle(cornerRadius: palette.look.radii.photo, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: palette.look.radii.photo, style: .continuous).stroke(MB.gain, lineWidth: selected ? 2.5 : 0))
                Text(title).mbText(.caption, color: MB.ink).lineLimit(2)
                if !detail.isEmpty { Text(detail).mbText(.micro, color: MB.inkSoft).lineLimit(2) }
            }
            .frame(width: width, alignment: .topLeading)
        }
        .buttonStyle(MBPressStyle())
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

struct HomeGarageRow: Equatable, Sendable, Identifiable {
    var car: HomeCar
    var where_: String
    var inside: Bool
    var outside: Bool
    var id: String { car.id }
}

struct HomeGarageRead: Equatable, Sendable {
    var title: String
    var countryCode: String
    var tier: Int
    var spaces: Int
    var drive: Int
    var bayText: String
    var look: GarageLook
    var rows: [HomeGarageRow]
    var inside: [HomeCar]
    var prices: [GarageLook: String]
    var extensionPrice: String?
    var weeksLeft: Int?
    var locked: Bool
}

struct HomeGarageSceneSummary: ScreenSummary {
    var read: HomeGarageRead?

    static func make(_ e: GameEngine, key: String) -> HomeGarageSceneSummary {
        guard let h = e.home(key) else { return HomeGarageSceneSummary(read: nil) }
        let cur: Currency = e.homeCurrency
        let cars: [HomeCar] = e.cars()
        let here: [HomeCar] = cars.filter { $0.homeID == key }
        let free: [HomeCar] = cars.filter { $0.homeID == nil }
        let rows: [HomeGarageRow] = (here + free).map { (c: HomeCar) -> HomeGarageRow in
            let parked: Bool = c.homeID == key
            return HomeGarageRow(car: c, where_: parked ? (c.onDrive ? "On the drive" : "In the garage") : "Not parked", inside: parked && !c.onDrive, outside: parked && c.onDrive)
        }
        var prices: [GarageLook: String] = [:]
        for look in GarageLook.allCases {
            let price: Double = e.garageLookPrice(look, for: key)
            if price > 0 { prices[look] = cur.compact(price) }
        }
        let bay: ParkingBay = h.garageBay
        return HomeGarageSceneSummary(read: HomeGarageRead(
            title: h.title, countryCode: h.countryCode, tier: h.tier, spaces: h.garageSpaces, drive: h.driveSpaces,
            bayText: h.garageSpaces == 0 ? "" : (h.garageSpaces == 1 ? "1 bay" : "\(h.garageSpaces) bays") + ", up to " + bay.length.oneDecimal + " m",
            look: e.garageLook(key), rows: rows, inside: here.filter { !$0.onDrive }, prices: prices,
            extensionPrice: e.garageExtensionCost(key).map { cur.compact($0) }, weeksLeft: e.garageExtensionWeeksLeft(key), locked: h.isLet))
    }
}

private enum GarageTab: String, CaseIterable, Hashable { case cars = "Cars", look = "Look" }

struct HomeGarageScenePage: View {
    let homeKey: String
    @Environment(GameStore.self) private var store
    @State private var tab: GarageTab = .cars
    @State private var preview: GarageLook?
    @State private var page = 0
    @State private var bare = false
    @State private var problem: String?
    @State private var blocked: String?
    @State private var pending: PendingAction?
    @State private var allCars = false
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let key: String = homeKey
        let s = store.summary("homes.garage.\(key)") { HomeGarageSceneSummary.make($0, key: key) }
        MBScroll {
            if let read = s?.read {
                scene(read)
                if !bare { panel(read) }
                driveway(read)
            } else {
                MBEmptyState.nothingFound(title: HomeRefusal.notOwned.message)
            }
        }
        .mbScreen(title: "Garage", subtitle: s?.read?.title ?? "", trailing: {
            Button { bare.toggle() } label: {
                MBIconView(.eye, size: 20, color: MB.ink).frame(width: MB.Space.touch, height: MB.Space.touch)
            }
            .accessibilityLabel(bare ? "Show the list" : "Show only the picture")
        })
        .mbConfirm($pending)
        .navigationDestination(isPresented: $allCars) { HomeGaragePage().mbScreen(title: "All your cars") }
        .accessibilityIdentifier("homes-garage-scene")
    }

    @ViewBuilder private func scene(_ read: HomeGarageRead) -> some View {
        if read.spaces > 0 {
            let pages: Int = max(1, (read.spaces + 1) / 2)
            let shown: [HomeCar] = Array(read.inside.dropFirst(min(page, pages - 1) * 2).prefix(2))
            HomeGaragePicture(look: preview ?? read.look, styles: shown.map(\.style), names: shown.map(\.title))
            if pages > 1 {
                MBHScroll {
                    ForEach(0..<pages, id: \.self) { (i: Int) in
                        MBChip(title: "Bays \(i * 2 + 1)-\(min(read.spaces, i * 2 + 2))", isSelected: page == i) { page = i }
                    }
                }
            }
            Text(read.bayText).mbText(.caption, color: MB.inkSoft)
        } else {
            Text("This home has a drive and no garage.").mbText(.body, color: MB.inkSoft)
        }
    }

    @ViewBuilder private func driveway(_ read: HomeGarageRead) -> some View {
        if read.drive > 0 {
            HomeHeading(text: "Driveway")
            HomePlotPicture(countryCode: read.countryCode, tier: read.tier, cars: read.rows.filter(\.outside).map(\.car))
        }
    }

    @ViewBuilder private func panel(_ read: HomeGarageRead) -> some View {
        if read.spaces > 0 && !read.locked {
            MBSegmented(selection: $tab, items: GarageTab.allCases, title: \.rawValue, label: "Garage")
        }
        HomeNotice(text: problem)
        if read.locked {
            Text(HomeRefusal.isLet.message).mbText(.caption, color: MB.inkSoft)
        } else if tab == .look && read.spaces > 0 {
            looks(read)
        } else {
            cars(read)
        }
    }

    @ViewBuilder private func cars(_ read: HomeGarageRead) -> some View {
        if let carID = blocked { advice(carID, read) }
        if read.rows.isEmpty {
            MBEmptyState.nothingYet(title: "No cars yet", actionTitle: "Open Marketplace") { store.openApp(.marketplace) }
        }
        let layout: AnyLayout = type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: MB.Space.xs)) : AnyLayout(HStackLayout(spacing: MB.Space.s))
        VStack(spacing: 0) {
            ForEach(read.rows) { (row: HomeGarageRow) in
                layout {
                    HomeCarPicture(style: row.car.style, onDrive: true)
                    VStack(alignment: .leading, spacing: MB.Space.xxs) {
                        Text(row.car.title).mbText(.name, color: MB.ink)
                        Text(row.where_).mbText(.caption, color: MB.inkSoft)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    VStack(spacing: MB.Space.xxs) {
                        if !row.inside && read.spaces > 0 { move("Move inside", row.car.id, onDrive: false) }
                        if !row.outside && read.drive > 0 { move("Park outside", row.car.id, onDrive: true) }
                    }
                }
                .accessibilityIdentifier("garage-row")
                MBHairline()
            }
        }
        if let weeks = read.weeksLeft {
            Text(weeks == 1 ? "Longer garage ready in 1 week." : "Longer garage ready in \(weeks) weeks.").mbText(.caption, color: MB.inkSoft)
        }
        Button("All your cars") { allCars = true }.buttonStyle(MBQuietButtonStyle())
    }

    private func move(_ title: String, _ carID: String, onDrive: Bool) -> some View {
        Button(title) {
            switch store.act({ (e: inout GameEngine) -> Result<Void, HomeRefusal> in e.parkCar(carID, in: homeKey, onDrive: onDrive) }) {
            case .success?:
                problem = nil
                blocked = nil
                MBHaptics.play(.tick)
            case .failure(let why)?:
                problem = why.message
                blocked = onDrive ? nil : carID
            case nil:
                break
            }
        }
        .buttonStyle(MBQuietButtonStyle())
        .fixedSize()
        .frame(minWidth: MB.Space.touch, minHeight: MB.Space.touch)
    }

    @ViewBuilder private func advice(_ carID: String, _ read: HomeGarageRead) -> some View {
        if let advice = store.engine?.parkingAdvice(carID, in: homeKey) {
            if advice.driveHasRoom {
                Button("Park outside") {
                    _ = store.act { (e: inout GameEngine) -> Result<Void, HomeRefusal> in e.parkCar(carID, in: homeKey, onDrive: true) }
                    problem = nil
                    blocked = nil
                }
                .buttonStyle(MBSecondaryButtonStyle())
            }
            if let other = advice.otherHome { Text("There is room for it at \(other).").mbText(.caption, color: MB.inkSoft) }
            if advice.canExtend, let price = read.extensionPrice {
                Button("Longer garage, " + price) { extend(price) }.buttonStyle(MBSecondaryButtonStyle())
            }
        }
    }

    private func extend(_ price: String) {
        pending = PendingAction(title: "Longer garage", message: "\(price). The builders need \(HomeParking.extensionWeeks) weeks.", button: "Build", alwaysAsk: true) {
            if case .failure(let why)? = store.act({ (e: inout GameEngine) -> Result<Void, HomeRefusal> in e.extendGarage(homeKey) }) { problem = why.message } else { problem = nil; blocked = nil }
        }
    }

    @ViewBuilder private func looks(_ read: HomeGarageRead) -> some View {
        MBHScroll {
            ForEach(GarageLook.allCases, id: \.self) { (look: GarageLook) in
                HomeChoiceCard(title: look.title, detail: look == read.look ? "Yours" : (read.prices[look] ?? "Free"), selected: look == (preview ?? read.look)) {
                    preview = look == read.look ? nil : look
                } picture: {
                    HomeGaragePicture(look: look, styles: [])
                }
                .accessibilityIdentifier("garage-look-" + look.rawValue)
            }
        }
        if let chosen = preview, chosen != read.look {
            HomePair {
            Button("Undo") { preview = nil }.buttonStyle(MBSecondaryButtonStyle())
            Button(read.prices[chosen].map { "Buy for " + $0 } ?? "Use this") {
                if case .failure(let why)? = store.act({ (e: inout GameEngine) -> Result<Void, HomeRefusal> in e.setGarageLook(chosen, in: homeKey) }) {
                    problem = why.message
                } else {
                    problem = nil
                    preview = nil
                    MBHaptics.play(.sealThud)
                }
            }
            .buttonStyle(MBPrimaryButtonStyle())
            .accessibilityIdentifier("garage-look-buy")
            }
        }
    }
}

struct HomePeek: View {
    let homeKey: String
    let garage: () -> Void
    let inside: () -> Void
    @Environment(GameStore.self) private var store

    var body: some View {
        let key: String = homeKey
        let s = store.summary("homes.garage.\(key)") { HomeGarageSceneSummary.make($0, key: key) }
        VStack(alignment: .leading, spacing: MB.Space.s) {
            if let read = s?.read {
                let parked: [HomeGarageRow] = read.rows.filter { $0.inside || $0.outside }
                Text(read.title).mbText(.name, color: MB.ink)
                Text("Your home, \(parked.count == 1 ? "1 car" : "\(parked.count) cars"), \(parked.filter(\.outside).count) parked outside").mbText(.caption, color: MB.inkSoft)
                HStack(spacing: MB.Space.s) {
                    Button("Garage", action: garage).buttonStyle(MBSecondaryButtonStyle())
                    Button("Go inside", action: inside).buttonStyle(MBPrimaryButtonStyle())
                }
            }
        }
        .accessibilityIdentifier("house-peek")
    }
}
