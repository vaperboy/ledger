import SwiftUI
import GameCore
import Property
import Simulation

enum CityMapOpen: Equatable {
    case ask, sellers, places, news, traffic
}

struct CityMapCard<Content: View>: View {
    var title: String = ""
    var line: String = ""
    var close: (() -> Void)? = nil
    var identifier: String = "city-card"
    @ViewBuilder var content: Content

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: MBLandShape.sheet, style: .continuous)
        VStack(alignment: .leading, spacing: MB.Space.s) {
            if !title.isEmpty || close != nil {
                HStack(alignment: .top, spacing: MB.Space.s) {
                    VStack(alignment: .leading, spacing: 0) {
                        if !title.isEmpty { Text(title).mbFace(19, 800, MB.ink, .title).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader) }
                        if !line.isEmpty { Text(line).mbFace(13, 500, MB.inkSoft).fixedSize(horizontal: false, vertical: true) }
                    }
                    Spacer(minLength: MB.Space.s)
                    if let close { CityMapCross(identifier: identifier + "-close", action: close) }
                }
            }
            content
        }
        .padding(MB.Space.page)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(shape.fill(CityMapGlass.card).mbMapShadow())
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(identifier)
    }
}

struct CityMapCross: View {
    var identifier: String
    var action: () -> Void

    var body: some View {
        Button {
            MBHaptics.play(.tick)
            action()
        } label: {
            MBIconView(.close, size: MB.Icon.s, color: MB.inkSoft)
                .frame(width: 34, height: 34)
                .background(Circle().fill(CityMapGlass.wellFill))
                .frame(width: MB.Space.touch, height: MB.Space.touch)
                .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityLabel("Close")
        .accessibilityIdentifier(identifier)
    }
}

struct CityMapCardFit<Content: View>: View {
    var most: CGFloat = 0.55
    @ViewBuilder var content: Content
    @State private var natural: CGFloat = 0

    var body: some View {
        ScrollView {
            content.onGeometryChange(for: CGFloat.self) { (g: GeometryProxy) -> CGFloat in g.size.height } action: { (now: CGFloat) in natural = now }
        }
        .scrollBounceBehavior(.basedOnSize)
        .frame(height: min(natural == 0 ? 240 : natural, UIScreen.main.bounds.height * most))
    }
}

struct CityMapWideButton: View {
    var title: String
    var main: Bool = true
    var pale: Bool = false
    var identifier: String
    var action: () -> Void

    var body: some View {
        Button {
            MBHaptics.play(.tick)
            action()
        } label: {
            Text(title)
                .mbFace(15, 800, main ? CityMapGlass.paper : pale ? CityMapGlass.sign : MB.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .padding(.horizontal, MB.Space.m)
                .frame(maxWidth: .infinity, minHeight: 52)
                .background(Capsule().fill(main ? CityMapGlass.sign : pale ? CityMapGlass.soft : CityMapGlass.wellFill))
                .contentShape(Capsule())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityIdentifier(identifier)
    }
}

struct CityMapChipRead: Equatable, Identifiable {
    enum Kind: Equatable { case places, layer, vans }

    var kind: Kind
    var title: String
    var identifier: String
    var opens = false
    var id: String { identifier }

    static func of(_ choice: CityMapChoice) -> [CityMapChipRead] {
        var out: [CityMapChipRead] = []
        if let places = choice.places {
            out.append(CityMapChipRead(kind: .places, title: CityMapText.title(places), identifier: places == .jobs ? "city-filter-jobs" : "city-chip-" + places.rawValue,
                                       opens: places != .mine))
        }
        if let layer = choice.layer { out.append(CityMapChipRead(kind: .layer, title: CityMapText.layer(layer), identifier: "city-chip-" + layer.rawValue)) }
        if choice.vans { out.append(CityMapChipRead(kind: .vans, title: "Vans", identifier: "city-chip-vans")) }
        return out
    }
}

struct CityMapSearchLine: View {
    var choice: CityMapChoice
    var listed: Bool
    var typing: Bool
    @Binding var query: String
    var listButton: Bool
    var open: () -> Void
    var tap: (CityMapChipRead.Kind) -> Void
    var drop: (CityMapChipRead.Kind) -> Void
    var flip: () -> Void

    var body: some View {
        let chips: [CityMapChipRead] = CityMapChipRead.of(choice)
        HStack(spacing: MB.Space.s) {
            Button(action: open) {
                MBIconView(.magnifier, size: MB.Icon.l, color: CityMapGlass.sign)
                    .frame(width: MB.Space.touch, height: MB.Space.touch)
                    .contentShape(Rectangle())
            }
            .buttonStyle(MBPressStyle())
            .accessibilityLabel("What do you want to see?")
            .accessibilityIdentifier("city-search")
            if typing {
                TextField("Search a street or a company", text: $query)
                    .mbFace(15, 700)
                    .autocorrectionDisabled()
                    .submitLabel(.search)
                    .frame(maxWidth: .infinity, minHeight: MB.Space.touch)
                    .accessibilityIdentifier("city-search-field")
            } else if chips.isEmpty {
                Button(action: open) {
                    Text(listed ? "All places" : "What do you want to see?")
                        .mbFace(15, 700, listed ? MB.ink : MB.inkSoft)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .frame(maxWidth: .infinity, minHeight: MB.Space.touch, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(MBPressStyle())
                .accessibilityIdentifier("city-search-words")
            } else {
                MBHScroll(spacing: MB.Space.s, bleeds: false) {
                    ForEach(chips) { (chip: CityMapChipRead) in pill(chip) }
                    if !listButton {
                        Button(action: open) {
                            Text("Search, colours, list").mbFace(14, 600, MB.inkSoft).lineLimit(1).frame(minHeight: MB.Space.touch)
                        }
                        .buttonStyle(MBPressStyle())
                        .accessibilityIdentifier("city-search-words")
                    }
                }
                .frame(maxWidth: .infinity)
            }
            if listButton {
                Button {
                    MBHaptics.play(.select)
                    flip()
                } label: {
                    Text(listed ? "Map" : "List")
                        .mbFace(14, 800, CityMapGlass.paper)
                        .padding(.horizontal, MB.Space.page)
                        .frame(minHeight: MB.Space.touch)
                        .background(Capsule().fill(CityMapGlass.sign))
                        .contentShape(Capsule())
                }
                .buttonStyle(MBPressStyle())
                .accessibilityIdentifier("city-list")
            }
        }
        .padding(.horizontal, MB.Space.s)
        .padding(.vertical, MB.Space.xs)
        .frame(maxWidth: .infinity, minHeight: 56)
        .background(Capsule().fill(CityMapGlass.card).mbMapShadow())
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("city-search-line")
        .coachAnchor(.mapActions)
    }

    private func pill(_ chip: CityMapChipRead) -> some View {
        HStack(spacing: 0) {
            Button {
                MBHaptics.play(.tick)
                tap(chip.kind)
            } label: {
                HStack(spacing: MB.Space.xs) {
                    Text(chip.title).mbFace(14, 800, CityMapGlass.dark).lineLimit(1)
                    if chip.opens { MBIconView(.chevron, size: MB.Icon.s, color: CityMapGlass.sign) }
                }
                    .padding(.leading, MB.Space.l)
                    .frame(minHeight: MB.Space.touch)
                    .contentShape(Rectangle())
            }
            .buttonStyle(MBPressStyle())
            .accessibilityIdentifier(chip.identifier)
            Button {
                MBHaptics.play(.select)
                drop(chip.kind)
            } label: {
                MBIconView(.close, size: MB.Icon.s, color: CityMapGlass.sign)
                    .padding(.horizontal, MB.Space.m)
                    .frame(minHeight: MB.Space.touch)
                    .contentShape(Rectangle())
            }
            .buttonStyle(MBPressStyle())
            .accessibilityLabel("Stop showing " + chip.title)
            .accessibilityIdentifier(chip.identifier + "-off")
        }
        .background(Capsule().fill(CityMapGlass.soft).padding(.vertical, MB.Space.xxs))
    }
}

struct CityAskRead: Equatable {
    var rent = 0
    var buy = 0
    var mine = 0
    var jobs = 0
    var vans = 0

    static func of(_ places: [CityPlaceRead], jobs: Int, vans: Int) -> CityAskRead {
        var read = CityAskRead(jobs: jobs, vans: vans)
        for place in places {
            if place.shows(.rent) { read.rent += 1 }
            if place.shows(.buy) { read.buy += 1 }
            if place.shows(.mine) { read.mine += 1 }
        }
        return read
    }

    static func found(_ places: [CityPlaceRead], query: String, names: [String: String], most: Int = 6) -> [CityPlaceRead] {
        let wanted: String = query.trimmingCharacters(in: .whitespaces)
        guard !wanted.isEmpty else { return [] }
        var out: [CityPlaceRead] = []
        for place in places {
            let words: [String?] = [place.place.address, names[place.id], place.holder?.company, place.holder?.name]
            if words.contains(where: { $0?.localizedStandardContains(wanted) == true }) {
                out.append(place)
                if out.count == most { break }
            }
        }
        return out
    }
}

struct CityAskSheet: View {
    var choice: CityMapChoice
    var read: CityAskRead
    var query: String
    var results: [CityPlaceRead]
    var rentArt: ArtShape?
    var mineArt: ArtShape?
    var pickPlaces: (CityMapChoice.Places) -> Void
    var pickLayer: (CityLayer) -> Void
    var pickVans: () -> Void
    var show: (String) -> Void
    var close: () -> Void

    var body: some View {
        CityMapCard(title: "What do you want to see?", line: "Tap to switch on. Tap again to switch off.", close: close, identifier: "city-ask") {
            CityMapCardFit(most: 0.42) {
                VStack(alignment: .leading, spacing: MB.Space.m) {
                    if query.trimmingCharacters(in: .whitespaces).isEmpty { tiles } else { found }
                }
            }
        }
    }

    @ViewBuilder private var found: some View {
        if results.isEmpty {
            Text("No street or company has that name here.").mbFace(13, 600, MB.inkSoft).accessibilityIdentifier("city-search-none")
        }
        ForEach(results) { (place: CityPlaceRead) in
            Button { show(place.id) } label: {
                HStack(spacing: MB.Space.s) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(place.place.address).mbFace(14, 800).lineLimit(2)
                        Text(CityMapText.state(place)).mbFace(12, 500, MB.inkSoft).lineLimit(2)
                    }
                    Spacer(minLength: MB.Space.s)
                    MBIconView(.chevron, size: MB.Icon.s, color: MB.inkSoft)
                }
                .frame(minHeight: MB.Space.touch)
                .contentShape(Rectangle())
            }
            .buttonStyle(MBPressStyle())
            .accessibilityIdentifier("city-found-\(place.id)")
        }
    }

    private var tiles: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("Show").mbFace(13, 800, CityMapGlass.sign)
            HStack(alignment: .top, spacing: MB.Space.s) {
                tile("To rent", "\(read.rent)", on: choice.places == .rent, id: "city-filter-forRent", { pickPlaces(.rent) }) { picture(rentArt, or: .storefront) }
                tile("To buy", "\(read.buy)", on: choice.places == .buy, id: "city-filter-forSale", { pickPlaces(.buy) }) { CityPlotThumb(id: "ask.plot", narrow: false) }
                tile("Mine", "\(read.mine)", on: choice.places == .mine, id: "city-filter-mine", { pickPlaces(.mine) }) { picture(mineArt, or: .building) }
                tile("Jobs", "\(read.jobs) for you", on: choice.places == .jobs, id: "city-filter-jobs-pick", { pickPlaces(.jobs) }) { MBIconView(.projects, size: MB.Icon.l, color: CityMapGlass.sign) }
                if LaterFeatures.offers(.deliveryVans) {
                    tile("Vans", "\(read.vans) out", on: choice.vans, id: "city-layer-vans", pickVans) { MBIconView(.truck, size: MB.Icon.l, color: CityMapGlass.sign) }
                }
            }
            Text("Colour the ground").mbFace(13, 800, CityMapGlass.sign)
            HStack(alignment: .top, spacing: MB.Space.s) {
                ForEach(CityLayer.allCases) { (layer: CityLayer) in
                    tile(CityMapText.layer(layer), "", on: choice.layer == layer, id: "city-layer-\(layer.rawValue)", { pickLayer(layer) }) {
                        ZStack {
                            LinearGradient(colors: [CityMapGlass.go, CityMapGlass.lit, CityMapGlass.stop], startPoint: .topLeading, endPoint: .bottomTrailing).opacity(0.55)
                            MBIconView(CityMapText.icon(layer), size: MB.Icon.l, color: CityMapGlass.dark)
                        }
                    }
                }
            }
            if let layer = choice.layer {
                MBHairline()
                CityLegendRow(words: CityMapText.key(layer), ink: MB.ink)
            }
        }
    }

    @ViewBuilder private func picture(_ art: ArtShape?, or icon: MBIcon) -> some View {
        if let art { BuildingPicture(art: art, height: 48) } else { MBIconView(icon, size: MB.Icon.l, color: CityMapGlass.sign) }
    }

    private func tile<Face: View>(_ title: String, _ count: String, on: Bool, id: String, _ action: @escaping () -> Void, @ViewBuilder face: () -> Face) -> some View {
        let shape = RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous)
        return Button {
            MBHaptics.play(.select)
            action()
        } label: {
            VStack(spacing: MB.Space.xxs) {
                face()
                    .frame(maxWidth: .infinity)
                    .aspectRatio(1, contentMode: .fit)
                    .background(shape.fill(CityMapGlass.soft))
                    .clipShape(shape)
                    .overlay { if on { shape.strokeBorder(CityMapGlass.lit, lineWidth: 3) } }
                    .overlay(alignment: .topTrailing) {
                        if on {
                            MBIconView(.check, size: MB.Icon.s, color: CityMapGlass.dark)
                                .frame(width: 22, height: 22)
                                .background(Circle().fill(CityMapGlass.lit))
                                .offset(x: 6, y: -6)
                        }
                    }
                Text(title).mbFace(12, 800).lineLimit(1).minimumScaleFactor(0.5)
                if !count.isEmpty { Text(count).mbFace(11, 500, MB.inkSoft).lineLimit(1).minimumScaleFactor(0.5) }
            }
            .frame(maxWidth: .infinity, minHeight: MB.Space.touch)
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityIdentifier(id)
    }
}

struct CitySellerCard: View {
    var title: String
    var counts: [CitySeller: Int]
    @Binding var seller: CitySeller

    static func word(_ seller: CitySeller) -> String {
        switch seller {
        case .anyone: return "All"
        case .city: return "The city"
        case .players: return "Players"
        }
    }

    var body: some View {
        CityMapCard(title: title, line: title == "To buy" ? "Who sells it?" : "Who rents it out?", identifier: "city-sellers") {
            MBSegmented(selection: $seller, items: CitySeller.allCases, title: { (one: CitySeller) -> String in
                Self.word(one) + " " + String(counts[one] ?? 0)
            }, label: "Who offers it", identifier: { (one: CitySeller) -> String in "city-seller-" + one.rawValue })
        }
    }
}

struct CityLegendRow: View {
    var words: [CityLegendWord]
    var ink: Color

    var body: some View {
        MBHScroll(spacing: MB.Space.l, bleeds: false) {
            ForEach(words, id: \.text) { (word: CityLegendWord) in
                HStack(spacing: MB.Space.xs) {
                    Capsule().fill(word.look == .good ? CityMapGlass.go : word.look == .bad ? CityMapGlass.stop : CityMapGlass.lit).frame(width: 22, height: 10)
                    Text(word.text).mbFace(13, 600, ink).lineLimit(1)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }
}

struct CityExplainCard: View {
    var title: String
    var line: String = ""
    var words: [CityLegendWord] = []
    var note: String = ""
    var open: (() -> Void)? = nil

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous)
        Button {
            guard let open else { return }
            MBHaptics.play(.tick)
            open()
        } label: {
            HStack(spacing: MB.Space.s) {
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(title).mbFace(14, 800, CityMapGlass.ink).fixedSize(horizontal: false, vertical: true)
                    if !line.isEmpty { Text(line).mbFace(13, 500, CityMapGlass.ink).fixedSize(horizontal: false, vertical: true) }
                    if !words.isEmpty { CityLegendRow(words: words, ink: CityMapGlass.ink) }
                    if !note.isEmpty { Text(note).mbFace(13, 500, CityMapGlass.ink).fixedSize(horizontal: false, vertical: true) }
                }
                Spacer(minLength: 0)
                if open != nil { MBIconView(.chevron, size: MB.Icon.s, color: CityMapGlass.ink) }
            }
            .padding(.horizontal, MB.Space.page)
            .padding(.vertical, MB.Space.m)
            .background(shape.fill(CityMapGlass.band))
            .contentShape(shape)
        }
        .buttonStyle(MBPressStyle())
        .accessibilityIdentifier("city-legend")
    }
}
