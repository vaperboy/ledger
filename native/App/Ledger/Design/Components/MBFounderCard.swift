import SwiftUI

/// The player's founder card: issued during a new career, shown alive on the profile.
struct MBFounderCard: View {
    struct Summary: Equatable {
        var name: String
        var look: AvatarLook?
        var flag: String
        var country: String
        var tradeLine: String
        var founderSince: String
        var netWorth: Double?
        var currencyCode: String?
        var level: Int?
        var trophies: [String]
    }

    enum Stage: Equatable { case blank, filling, signed, stamped, live }

    var summary: Summary
    var stage: Stage

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(stage == .blank ? "" : summary.name).font(.title2.weight(.semibold)).foregroundStyle(MB.ink)
            Text("\(summary.flag) \(summary.country)").font(.caption).foregroundStyle(MB.inkSoft)
            Text(summary.tradeLine).font(.caption).foregroundStyle(MB.inkSoft)
            Text("Founder since \(summary.founderSince)").font(.caption2).foregroundStyle(MB.inkFaint)
            if stage == .stamped || stage == .live { MBSeal(text: "Founder") }
        }
        .padding(16)
        .frame(maxWidth: 300, alignment: .leading)
        .aspectRatio(1.586, contentMode: .fit)
        .background(RoundedRectangle(cornerRadius: MB.Radius.card).stroke(MB.hair, lineWidth: 1))
        .animation(.easeOut(duration: 0.3), value: stage)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Founder card. \(summary.name), \(summary.country), \(summary.tradeLine).")
    }
}
