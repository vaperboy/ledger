import SwiftUI
import Countries
import Simulation

struct CityStaffingCard: View {
    var placeID: String
    var town: String
    var select: ((String) -> Void)? = nil
    @Environment(GameStore.self) private var store
    @State private var nearby: [CityEasierPlace]?

    var body: some View {
        if let read = store.engine?.cityStaffing(placeID: placeID), read.hard {
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                Text("Hard to staff").mbFace(12, 800, MB.caution)
                    .padding(.horizontal, MB.Space.m)
                    .padding(.vertical, MB.Space.xs)
                    .background(Capsule().fill(MBInk(MB.well)))
                row(read.hasStop, read.hasStop ? "A bus or tram is nearby" : "No bus or tram nearby")
                row(false, "Staff travel about \(read.minutes) minutes")
                row(false, "Staff ask about " + Figures.percentPoints(Double(read.askPercent), decimals: 0) + " more pay")
                if read.rentLow { row(true, "Rent is low for \(town)") }
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("city-hard-to-staff")
            Button("See places near homes") {
                MBHaptics.play(.tick)
                nearby = nearby == nil ? store.engine?.cityPlacesNearHomes(like: placeID) ?? [] : nil
            }
            .buttonStyle(MBQuietButtonStyle(textOnly: true))
            .frame(minHeight: MB.Space.touch)
            .accessibilityIdentifier("city-near-homes")
            if let nearby {
                if nearby.isEmpty { Text("No free place closer to homes right now.").mbFace(12, 500, MB.inkSoft) }
                ForEach(nearby) { (found: CityEasierPlace) in
                    Button {
                        let parts: [String] = found.placeID.split(separator: ".").map(String.init)
                        if let select {
                            select(found.placeID)
                        } else if parts.count > 2 {
                            store.push(.cityPlace(countryCode: parts[0], cityID: parts[1], placeID: found.placeID))
                        }
                    } label: {
                        CityAreaRow(icon: .check, tint: MB.gain, title: found.address, detail: "Staff travel about \(found.minutes) minutes",
                                    value: store.compact(Double(found.monthlyRent)))
                    }
                    .buttonStyle(MBPressStyle())
                    .accessibilityIdentifier("city-near-\(found.placeID)")
                }
            }
        }
    }

    private func row(_ good: Bool, _ words: String) -> some View {
        HStack(spacing: MB.Space.s) {
            Text(good ? "\u{2713}" : "\u{2715}").mbFace(13, 800, good ? MB.gain : MB.loss)
            Text(words).mbFace(13, 600, MB.ink)
        }
    }
}
