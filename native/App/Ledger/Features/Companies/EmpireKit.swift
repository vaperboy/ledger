import SwiftUI
import Simulation

enum EmpireArt {
    // One place that turns a company, trade or logo into the picture inside a crest well.
    static func trade(_ tradeID: String) -> MBArtKey { .file("trade." + tradeID) }

    static func logo(_ logoID: String) -> MBArtKey? {
        guard !logoID.isEmpty else { return nil }
        return .cell(sheet: "logos", cell: ArtLibrary.logoKey(for: logoID) ?? logoID)
    }

    static func company(_ id: Int, in e: GameEngine) -> MBArtKey {
        logo(e.companyLogoID(companyID: id)) ?? trade(e.state.company(id)?.type ?? "")
    }
}

enum EmpireBuyerGlyph {
    static func icon(forBuyer name: String) -> MBIcon {
        let n = name.lowercased()
        if ["fund", "capital", "partners", "equity"].contains(where: { n.contains($0) }) { return .bank }
        if n.contains("rival") { return .flag }
        if n.contains("angel") || n.contains("investor") { return .star }
        return .person
    }
}

struct OwnershipBar: View, Equatable {
    struct Segment: Equatable, Identifiable {
        let id: String
        var label: String
        var percent: Double
        var isYou: Bool
        var color: Color? = nil
    }

    var segments: [Segment]
    var highlight: String? = nil

    @Environment(\.mbMotion) private var motion

    static func == (a: OwnershipBar, b: OwnershipBar) -> Bool {
        a.segments == b.segments && a.highlight == b.highlight
    }

    private var colours: [String: Color] {
        let palette: [Color] = [MB.info, MB.series4, MB.series5]
        var out: [String: Color] = [:]
        var index = 0
        for s in segments {
            if let c = s.color {
                out[s.id] = c
            } else if s.isYou {
                out[s.id] = MB.brassHi
            } else {
                out[s.id] = index < palette.count ? palette[index] : MB.inkSoft
                index += 1
            }
        }
        return out
    }

    private var spoken: String {
        segments.map { (s: Segment) -> String in "\(s.isYou ? "You" : s.label) \(Int(s.percent.rounded())) percent" }.joined(separator: ", ")
    }

    var body: some View {
        let colours = colours
        VStack(alignment: .leading, spacing: MB.Space.s) {
            GeometryReader { geo in
                let gaps = CGFloat(max(0, segments.count - 1)) * 2
                let usable = max(0, geo.size.width - gaps)
                HStack(spacing: 2) {
                    ForEach(segments) { (s: Segment) in
                        Capsule()
                            .fill(colours[s.id] ?? MB.inkSoft)
                            .shadow(color: s.isYou ? MB.glowHot : .clear, radius: s.isYou ? 6 : 0)
                            .overlay { if highlight == s.id { Capsule().strokeBorder(MB.brassHi, lineWidth: 1.5) } }
                            .frame(width: usable * CGFloat(max(0, min(100, s.percent)) / 100))
                    }
                    Spacer(minLength: 0)
                }
            }
            .frame(height: 12)
            .background(Capsule().fill(MB.well))
            .overlay(Capsule().strokeBorder(MB.hair, lineWidth: MB.Stroke.hair))
            .animation(MBMotion.resolved(.gauge, motion), value: segments)
            WrapRow(spacing: MB.Space.m) {
                ForEach(Array(segments.prefix(4))) { (s: Segment) in
                    HStack(spacing: 6) {
                        Circle().fill(colours[s.id] ?? MB.inkSoft).frame(width: 6, height: 6)
                        Text(s.isYou ? "You" : s.label).mbText(.caption, color: MB.inkSoft).lineLimit(1)
                        Text("\(Int(s.percent.rounded()))%").mbText(.smallFigure, color: MB.ink)
                    }
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Ownership")
        .accessibilityValue(spoken)
    }
}

enum EmpireSeenStore {
    // Remembers which week of a recurring result the player has already watched, so a moment plays once.
    static func lastSeen(_ key: String) -> Int {
        UserDefaults.standard.integer(forKey: "empire.seen." + key)
    }

    static func markSeen(_ key: String, _ value: Int) {
        UserDefaults.standard.set(value, forKey: "empire.seen." + key)
    }
}
