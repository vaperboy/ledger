import SwiftUI
import Countries
import Simulation

struct CityStaffingCard: View {
    var placeID: String
    var town: String
    @Environment(GameStore.self) private var store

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
        }
    }

    private func row(_ good: Bool, _ words: String) -> some View {
        HStack(spacing: MB.Space.s) {
            Text(good ? "\u{2713}" : "\u{2715}").mbFace(13, 800, good ? MB.gain : MB.loss)
            Text(words).mbFace(13, 600, MB.ink)
        }
    }
}
