import Countries
import SwiftUI
import Simulation

enum EmpireArt {
    static func trade(_ tradeID: String) -> MBArtKey { .file("trade." + tradeID) }

    static func company(_ id: Int, in e: GameEngine) -> MBArtKey {
        TradeArt.crest(logoID: e.companyLogoID(companyID: id), tradeID: e.state.company(id)?.type ?? "")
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
    @Environment(\.mbPalette) private var palette

    static func == (a: OwnershipBar, b: OwnershipBar) -> Bool {
        a.segments == b.segments && a.highlight == b.highlight
    }

    private var colours: [String: Color] {
        let tones: [Color] = [palette.onPage(MB.info), palette.onPage(MB.series4), palette.onPage(MB.series5)]
        var out: [String: Color] = [:]
        var index = 0
        for s in segments {
            if let c = s.color {
                out[s.id] = palette.onPage(c)
            } else if s.isYou {
                out[s.id] = palette.onPage(MB.brassHi)
            } else {
                out[s.id] = index < tones.count ? tones[index] : palette.onPage(MB.inkSoft)
                index += 1
            }
        }
        return out
    }

    private var spoken: String {
        segments.map { (s: Segment) -> String in "\(s.isYou ? "You" : s.label) \(Figures.percentPoints(s.percent, decimals: 0))" }.joined(separator: ", ")
    }

    var body: some View {
        let colours: [String: Color] = colours
        let hollow: Set<String> = Set(segments.enumerated().filter { !$0.offset.isMultiple(of: 2) }.map { $0.element.id })
        VStack(alignment: .leading, spacing: MB.Space.s) {
            GeometryReader { geo in
                let gaps = CGFloat(max(0, segments.count - 1)) * 2
                let usable = max(0, geo.size.width - gaps)
                HStack(spacing: MB.Space.xxs) {
                    ForEach(segments) { (s: Segment) in
                        let colour: Color = colours[s.id] ?? palette.onPage(MB.inkSoft)
                        Capsule()
                            .fill(colour.opacity(hollow.contains(s.id) ? 0.4 : 1))
                            .overlay { if hollow.contains(s.id) { Capsule().strokeBorder(colour, lineWidth: MB.Stroke.rim) } }
                            .overlay { if highlight == s.id { Capsule().strokeBorder(MBPageInk(MB.brassHi), lineWidth: 1.5) } }
                            .frame(width: usable * CGFloat(max(0, min(100, s.percent)) / 100))
                    }
                    Spacer(minLength: 0)
                }
            }
            .frame(height: 12)
            .background(Capsule().fill(MBPageInk(MB.well)))
            .overlay(Capsule().strokeBorder(MBPageInk(MB.hair), lineWidth: MB.Stroke.hair))
            .animation(MBMotion.resolved(.gauge, motion), value: segments)
            WrapRow(spacing: MB.Space.m) {
                ForEach(Array(segments.prefix(4))) { (s: Segment) in
                    HStack(spacing: MB.Space.s) {
                        let colour: Color = colours[s.id] ?? palette.onPage(MB.inkSoft)
                        Circle().fill(colour.opacity(hollow.contains(s.id) ? 0.4 : 1))
                            .overlay { if hollow.contains(s.id) { Circle().strokeBorder(colour, lineWidth: MB.Stroke.rim) } }
                            .frame(width: 8, height: 8)
                        Text(s.isYou ? "You" : s.label).mbText(.caption, color: MB.inkSoft)
                        Text("\(Figures.percentPoints(s.percent, decimals: 0))").mbText(.smallFigure, color: MB.ink)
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
    static func lastSeen(_ key: String) -> Int {
        UserDefaults.standard.integer(forKey: "empire.seen." + key)
    }

    static func markSeen(_ key: String, _ value: Int) {
        UserDefaults.standard.set(value, forKey: "empire.seen." + key)
    }
}
