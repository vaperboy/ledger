import Countries
import SwiftUI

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

struct NameRevealRenderer: TextRenderer, Animatable {
    var elapsed: Double
    var letterDelay: Double
    var window: Double

    var animatableData: Double {
        get { elapsed }
        set { elapsed = newValue }
    }

    func draw(layout: Text.Layout, in ctx: inout GraphicsContext) {
        var index = 0
        for line in layout {
            for run in line {
                for glyph in run {
                    var copy = ctx
                    let start = Double(index) * letterDelay
                    copy.opacity = min(max((elapsed - start) / window, 0), 1)
                    copy.draw(glyph)
                    index += 1
                }
            }
        }
    }
}

struct MBTradeHero: View, Equatable {
    enum Style: Equatable { case full, strip }

    let summary: MBTradeHeroSummary
    var style: Style = .full

    static func == (a: MBTradeHero, b: MBTradeHero) -> Bool { a.summary == b.summary && a.style == b.style }

    @Environment(GameStore.self) private var store
    @Environment(\.ledgerReduceMotion) private var reduceMotion
    @State private var shown: Double = 0
    @State private var settled = false
    @State private var width: CGFloat = 360
    @State private var flash: Color? = nil
    @State private var nameReveal: Double = 1000
    @State private var nameAppeared = false

    private let crestInset: CGFloat = MB.Space.l

    private var bandHeight: CGFloat { min(0.42 * width, 134) }

    private var currency: Currency? {
        if let e = store.engine, let c = e.state.company(summary.companyID) {
            let own = e.currency(for: c)
            if own.country.currencyCode == summary.currencyCode { return own }
        }
        if let country = (try? CountryBook.bundled())?.countries.first(where: { $0.currencyCode == summary.currencyCode }) {
            return Currency(country: country, rates: ExchangeRates())
        }
        return store.engine?.homeCurrency
    }

    private var spokenWorth: String {
        NumberStyle.home.grouped(summary.worth) + "\u{00A0}" + summary.currencyCode
    }

    var body: some View {
        Group {
            switch style {
            case .full: full
            case .strip: strip
            }
        }
        .onAppear {
            settle()
            nameAppeared = true
        }
        .onChange(of: summary.name) { old, new in
            guard nameAppeared, old != new else { return }
            revealName(new)
        }
        .onChange(of: summary.gaugeFraction) { _, new in shown = new }
        .onChange(of: summary.worth) { old, new in
            guard old != new else { return }
            flash = nil
            let tone = new > old ? MB.gain : MB.loss
            Task { @MainActor in flash = tone }
        }
    }

    private func revealName(_ name: String) {
        let letterDelay: Double = reduceMotion ? 0 : 0.03
        let window: Double = reduceMotion ? 0.15 : 0.12
        let span: Double = Double(name.count) * letterDelay + window
        nameReveal = 0
        Task { @MainActor in
            withAnimation(MBMotion.timed(.linear, span)) { nameReveal = span }
        }
    }

    private func settle() {
        guard !settled, style == .full else { return }
        settled = true
        if reduceMotion {
            shown = summary.gaugeFraction
            return
        }
        Task { @MainActor in
            await MBMotion.sleep(0.42)
            shown = summary.gaugeFraction
        }
    }

    private var full: some View {
        VStack(spacing: 0) {
            MBPictureBand(art: summary.picture, kind: summary.kindLine, status: (summary.statusText, summary.status), height: bandHeight,
                          captionInset: crestInset + 78 + MB.Space.m)
                .saturation(summary.lightsOff ? 0 : 1)
                .brightness(summary.lightsOff ? -0.35 : 0)
                .overlay(alignment: .bottomLeading) {
                    MBCrestWell(art: summary.crest, size: .s78, label: summary.name)
                        .opacity(summary.lightsOff ? 0.7 : 1)
                        .padding(.leading, crestInset)
                        .padding(.bottom, MB.Space.m)
                }
            HStack(alignment: .top, spacing: MB.Space.m) {
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(summary.name)
                        .mbText(.screenTitle)
                        .textRenderer(NameRevealRenderer(elapsed: nameReveal, letterDelay: reduceMotion ? 0 : 0.03, window: reduceMotion ? 0.15 : 0.12))
                        .mbTravelTarget(id: "name-" + summary.routeKey)
                    if let currency {
                        MBRollingFigure(value: summary.worth, currency: currency, role: .heroFigure, kind: .amount, feedback: false)
                            .mbTravelTarget(id: "figure-" + summary.routeKey)
                    }
                    Text("What you could sell it for").mbText(.caption, color: MB.inkSoft).lineLimit(1).minimumScaleFactor(0.8)
                }
                Spacer(minLength: 0)
                VStack(spacing: MB.Space.xxs) {
                    MBRingGauge(value: shown, label: summary.gaugeLabel, tone: summary.gaugeTone, size: .s64, centre: summary.gaugeCentre)
                    Text(summary.gaugeLabel).mbText(.caption, color: MB.ink).lineLimit(1).minimumScaleFactor(0.8)
                    Text(summary.gaugeCaption).mbText(.micro, color: MB.inkFaint).lineLimit(1).minimumScaleFactor(0.8)
                }
                .multilineTextAlignment(.center)
                .frame(width: 96)
            }
            .padding(.horizontal, crestInset)
            .padding(.vertical, MB.Space.m)
        }
        .mbCard()
        .mbEdgeFlash(flash, radius: MB.Radius.card)
        .animation(MBMotion.dim, value: summary.lightsOff)
        .animation(MBMotion.fade, value: summary.statusText)
        .onGeometryChange(for: CGFloat.self, of: { $0.size.width }) { width = $0 }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(summary.name), \(summary.kindLine.replacingOccurrences(of: " \u{00B7} ", with: " in ")), \(summary.statusText), worth \(spokenWorth)")
        .accessibilityValue("\(summary.gaugeLabel), \(summary.gaugeCentre) \(summary.gaugeCaption)")
    }

    private var strip: some View {
        HStack(spacing: MB.Space.m) {
            MBCrestWell(art: summary.crest, size: .s44, label: summary.name)
                .opacity(summary.lightsOff ? 0.7 : 1)
            VStack(alignment: .leading, spacing: 0) {
                Text(summary.name).mbText(.name)
                if let currency {
                    MBMoney(amount: summary.worth, currency: currency, role: .rowFigure)
                } else {
                    Text(summary.kindLine).mbText(.caption, color: MB.inkSoft)
                }
            }
            Spacer(minLength: 0)
            MBStatusPill(text: summary.statusText, state: summary.status)
            if !summary.gaugeLabel.isEmpty {
                VStack(alignment: .trailing, spacing: 0) {
                    Text(summary.gaugeCentre).mbText(.rowFigure).lineLimit(1)
                    Text(summary.gaugeLabel).mbText(.micro, color: MB.inkSoft).lineLimit(1).minimumScaleFactor(0.8)
                }
                .fixedSize()
            }
        }
        .padding(.horizontal, MB.Space.m)
        .frame(height: 64)
        .mbCard(lift: .flat)
        .animation(MBMotion.fade, value: summary.statusText)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(summary.name), worth \(spokenWorth), \(summary.statusText), \(summary.gaugeLabel) \(summary.gaugeCentre)")
    }
}
