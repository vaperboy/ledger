import SwiftUI
import GameCore
import Simulation

struct HomeGarageSpot: Equatable, Sendable, Identifiable {
    var id: String
    var title: String
    var garageFree: Int
    var driveFree: Int
}

struct HomeGarageSummary: ScreenSummary {
    var cars: [HomeCar]
    var places: [String: String]
    var spots: [HomeGarageSpot]
    var factory: [OwnProduction]

    static func make(_ e: GameEngine) -> HomeGarageSummary {
        let cars: [HomeCar] = e.cars()
        let homes: [Home] = e.homes().filter { !$0.isLet }
        var places: [String: String] = [:]
        for car in cars {
            guard let key = car.homeID, let home = homes.first(where: { $0.id == key }) else { continue }
            places[car.id] = home.title + (car.onDrive ? ", on the drive" : ", in the garage")
        }
        let spots: [HomeGarageSpot] = homes.filter { $0.carSpaces > 0 }.map { (h: Home) -> HomeGarageSpot in
            let here: [HomeCar] = cars.filter { $0.homeID == h.id }
            return HomeGarageSpot(id: h.id, title: h.title, garageFree: max(0, h.garageSpaces - here.filter { !$0.onDrive }.count),
                                  driveFree: max(0, h.driveSpaces - here.filter(\.onDrive).count))
        }
        return HomeGarageSummary(cars: cars, places: places, spots: spots, factory: e.ownProducedVehicles())
    }
}

struct HomeGaragePage: View {
    @Environment(GameStore.self) private var store
    @State private var picked: HomeCar?
    @State private var problem: String?

    var body: some View {
        let s = store.summary("homes.garage", HomeGarageSummary.make)
        MBScroll {
            if let s {
                HomeNotice(text: problem)
                if s.cars.isEmpty {
                    MBEmptyState.nothingYet(title: "No cars yet", actionTitle: "Open Marketplace") { store.openApp(.marketplace) }
                } else {
                    VStack(spacing: 0) {
                        ForEach(s.cars) { (car: HomeCar) in
                            Button { picked = car } label: {
                                HStack(spacing: MB.Space.s) {
                                    HomeCarPicture(style: car.style, onDrive: car.onDrive)
                                    VStack(alignment: .leading, spacing: MB.Space.xxs) {
                                        Text(car.title).mbText(.name, color: MB.ink)
                                        Text(s.places[car.id] ?? "Not parked").mbText(.caption, color: MB.inkSoft)
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    Text("Move")
                                        .mbText(.caption, color: MB.gain)
                                        .padding(.horizontal, MB.Space.m)
                                        .padding(.vertical, MB.Space.xs)
                                        .background(Capsule().fill(MB.gain.opacity(0.12)))
                                }
                                .padding(.vertical, MB.Space.xs)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(MBRowButtonStyle())
                            .accessibilityIdentifier("garage-car")
                            MBHairline()
                        }
                    }
                }
                if !s.factory.isEmpty {
                    HomeHeading(text: "From your factory")
                    VStack(spacing: 0) {
                        ForEach(s.factory) { (made: OwnProduction) in
                            HStack(spacing: MB.Space.s) {
                                MBRow(title: made.title, subtitle: "\(made.quantity) in stock")
                                Button("Keep one") { take(made.id) }
                                    .buttonStyle(MBQuietButtonStyle(textOnly: true))
                                    .frame(minWidth: MB.Space.touch, minHeight: MB.Space.touch)
                            }
                            MBHairline()
                        }
                    }
                }
            }
        }
        .accessibilityIdentifier("homes-garage")
        .mbSheet(item: $picked, title: { (car: HomeCar) -> String in car.title }, detent: .page) { (car: HomeCar) in sheet(car, spots: s?.spots ?? []) }
    }

    private func sheet(_ car: HomeCar, spots: [HomeGarageSpot]) -> some View {
        VStack(spacing: 0) {
            if spots.isEmpty {
                Text("None of your homes has parking.").mbText(.body, color: MB.inkSoft)
            }
            ForEach(spots) { (spot: HomeGarageSpot) in
                if spot.garageFree > 0 {
                    choice(spot.title, "Garage, \(spot.garageFree) free") { $0.parkCar(car.id, in: spot.id, onDrive: false) }
                }
                if spot.driveFree > 0 {
                    choice(spot.title, "Drive, \(spot.driveFree) free") { $0.parkCar(car.id, in: spot.id, onDrive: true) }
                }
            }
            if car.homeID != nil {
                choice("Take it away", "") { $0.unparkCar(car.id) }
            }
        }
    }

    private func choice(_ title: String, _ detail: String, _ body: @escaping (inout GameEngine) -> Result<Void, HomeRefusal>) -> some View {
        VStack(spacing: 0) {
            Button {
                if case .failure(let why)? = store.act(body) { problem = why.message } else { problem = nil; MBHaptics.play(.tick) }
                picked = nil
            } label: {
                MBRow(title: title, subtitle: detail.isEmpty ? nil : detail)
            }
            .buttonStyle(MBRowButtonStyle())
            MBHairline()
        }
    }

    private func take(_ good: String) {
        if case .failure(let why)? = store.act({ (e: inout GameEngine) -> Result<String, HomeRefusal> in e.takeOwnProducedVehicle(good) }) { problem = why.message } else { problem = nil }
    }
}
