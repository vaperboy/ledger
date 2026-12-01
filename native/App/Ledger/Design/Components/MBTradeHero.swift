import SwiftUI
import Simulation

struct MBTradeHeroSummary: Equatable, Sendable {
    var companyID: Int
    var routeKey: String
    var name: String
    var kindLine: String
    var picture: MBArtKey
    var crest: MBArtKey
    var status: MBStatusPill.State
    var statusText: String
    var lightsOff: Bool
    var worth: Double
    var currencyCode: String
    var gaugeLabel: String
    var gaugeFraction: Double
    var gaugeCentre: String
    var gaugeCaption: String
    var gaugeTone: MBRingGauge.Tone
    var hasGaugeData: Bool
}

struct MBTradeHero: View, Equatable {
    enum Style: Equatable { case full, strip }

    let summary: MBTradeHeroSummary
    var style: Style = .full

    @Environment(GameStore.self) private var store

    static func == (a: MBTradeHero, b: MBTradeHero) -> Bool { a.summary == b.summary && a.style == b.style }

    var body: some View {
        switch style {
        case .full: full
        case .strip: strip
        }
    }

    private var full: some View {
        VStack(alignment: .leading, spacing: 0) {
            MBPictureBand(art: summary.picture, kind: summary.kindLine, status: (summary.statusText, summary.status), height: 100)
                .saturation(summary.lightsOff ? 0 : 1)
                .brightness(summary.lightsOff ? -0.35 : 0)
                .animation(.easeInOut(duration: 0.6), value: summary.lightsOff)
                .overlay(alignment: .bottomLeading) {
                    MBCrestWell(art: summary.crest, size: .s78, label: summary.name)
                        .opacity(summary.lightsOff ? 0.7 : 1)
                        .padding(.leading, 16)
                        .offset(y: 39)
                }
            HStack(alignment: .top, spacing: MB.Space.m) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(summary.name)
                        .mbText(.screenTitle)
                        .lineLimit(1)
                        .mbTravelTarget(id: "name-" + summary.routeKey)
                    figure
                        .mbTravelTarget(id: "figure-" + summary.routeKey)
                    Text("What you could sell it for").mbText(.caption, color: MB.inkSoft)
                }
                Spacer(minLength: 0)
                VStack(spacing: 2) {
                    MBRingGauge(value: summary.gaugeFraction, label: summary.gaugeLabel, tone: summary.gaugeTone, size: .s64,
                                centreText: summary.hasGaugeData ? summary.gaugeCentre : "-")
                    Text(summary.gaugeLabel).mbText(.caption, color: MB.ink).multilineTextAlignment(.center)
                    Text(summary.gaugeCaption).mbText(.micro, color: MB.inkFaint).multilineTextAlignment(.center)
                }
                .frame(maxWidth: 96)
            }
            .padding(.horizontal, MB.Space.l)
            .padding(.top, 44)
            .padding(.bottom, MB.Space.l)
        }
        .mbCard()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(summary.name), \(summary.kindLine), \(summary.statusText), worth \(formatted(summary.worth))")
        .accessibilityValue("\(summary.gaugeLabel), \(summary.gaugeCentre) \(summary.gaugeCaption)")
    }

    private var strip: some View {
        HStack(spacing: MB.Space.m) {
            MBCrestWell(art: summary.crest, size: .s44, label: summary.name)
            VStack(alignment: .leading, spacing: 0) {
                Text(summary.name).mbText(.name).lineLimit(1)
                Text(summary.kindLine).mbText(.caption, color: MB.inkSoft).lineLimit(1)
            }
            Spacer(minLength: 0)
            MBStatusPill(text: summary.statusText, state: summary.status)
            MBRingGauge(value: summary.gaugeFraction, label: summary.gaugeLabel, tone: summary.gaugeTone, size: .s28)
        }
        .padding(.horizontal, MB.Space.l)
        .frame(height: 64)
        .mbCard(lift: .flat)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(summary.name), \(summary.statusText), \(summary.gaugeLabel) \(summary.gaugeCentre)")
    }

    @ViewBuilder private var figure: some View {
        if let e = store.engine, let co = e.state.company(summary.companyID) {
            let currency = e.currency(for: co)
            MBRollingFigure(value: summary.worth, format: { (v: Double) -> String in currency.display(v).tidyMoney })
                .mbText(.heroFigure)
        } else {
            Text("").mbText(.heroFigure)
        }
    }

    private func formatted(_ v: Double) -> String {
        guard let e = store.engine, let co = e.state.company(summary.companyID) else { return "" }
        return e.currency(for: co).display(v).tidyMoney
    }
}
