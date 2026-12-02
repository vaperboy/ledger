import SwiftUI

struct FoundingMoment: View {
    struct Summary: Equatable {
        var companyName: String
        var tradeID: String
        var tradeName: String
        var cityName: String
        var cost: Double
        var cashBefore: Double
        var cashAfter: Double
        var loan: Double
        var currency: Currency
        var dateText: String
        var first: Bool
        var companyID: Int?
        var opensLine: String

        static func == (a: Summary, b: Summary) -> Bool {
            a.companyName == b.companyName && a.tradeID == b.tradeID && a.tradeName == b.tradeName
                && a.cityName == b.cityName && a.cost == b.cost && a.cashBefore == b.cashBefore
                && a.cashAfter == b.cashAfter && a.loan == b.loan && a.currency.rate == b.currency.rate
                && a.dateText == b.dateText && a.first == b.first && a.companyID == b.companyID
                && a.opensLine == b.opensLine
        }
    }

    private let copyInset: CGFloat = 30
    private let cardHeight: CGFloat = 300

    @Environment(GameStore.self) private var store
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.ledgerReduceMotion) private var reduceMotion
    @AccessibilityFocusState private var titleFocused: Bool

    @State private var tagShown = true
    @State private var titleShown = true
    @State private var cardShown = true
    @State private var copyShown = true
    @State private var nameProgress: Double = 1
    @State private var costShown: Double = 0
    @State private var cashShown: Double = 0
    @State private var underlineShown = true
    @State private var chromeOut = false
    @State private var gone = false

    private var center: FoundingCenter { FoundingCenter.shared }

    var body: some View {
        if let s = center.moment {
            GeometryReader { geo in
                let w = geo.size.width
                let h = geo.size.height
                let cardTop = max(150, 160 + (h - 190 - 160 - cardHeight) / 2)
                ZStack(alignment: .top) {
                    backdrop(s, w: w, h: h, cardMid: cardTop + cardHeight / 2)
                    MBTag(text: "Founded · " + s.dateText)
                        .padding(.top, 78)
                        .opacity(tagShown && !chromeOut ? 1 : 0)
                    title(w: w)
                        .padding(.top, 113)
                    MBGoldDust(layer: .front)
                        .opacity(chromeOut ? 0 : 1)
                        .allowsHitTesting(false)
                    card(s, width: w - 52)
                        .padding(.top, cardTop)
                    copy(s, w: w)
                        .padding(.top, cardTop + cardHeight + 18)
                    continueButton
                        .padding(.horizontal, 26)
                        .frame(maxHeight: .infinity, alignment: .bottom)
                        .padding(.bottom, 50)
                }
                .frame(width: w, height: h, alignment: .top)
                .contentShape(Rectangle())
            }
            .ignoresSafeArea()
            .opacity(gone ? 0 : 1)
            .accessibilityAddTraits(.isModal)
            .onAppear {
                titleFocused = true
                cashShown = s.cashAfter
                costShown = s.cost
            }
            .task(id: center.phase) { await travel() }
        }
    }

    private func backdrop(_ s: Summary, w: CGFloat, h: CGFloat, cardMid: CGFloat) -> some View {
        ZStack {
            MB.groundDeep
            if s.first, ArtIndex.has("moment.founding") {
                ArtImage(source: ArtIndex.url("moment.founding").map { .file($0) }, size: CGSize(width: w, height: h), contentMode: .fill) {
                    Color.clear
                }
                .frame(width: w, height: h, alignment: .top)
                .clipped()
                .opacity(0.55)
                .mask(
                    LinearGradient(
                        stops: [.init(color: .black, location: 0.55), .init(color: .clear, location: 0.85)],
                        startPoint: .top, endPoint: .bottom
                    )
                )
            }
            RadialGradient(
                colors: [MB.brassHi.opacity(0.26), MB.brass.opacity(0.07), .clear],
                center: .center, startRadius: 0, endRadius: 125
            )
            .frame(width: 250, height: 240)
            .position(x: w / 2, y: cardMid)
            if s.first {
                MBRays(turning: !reduceMotion)
                    .position(x: w / 2, y: cardMid)
                    .opacity(0.5)
            }
            MBGoldDust(layer: .far)
        }
        .frame(width: w, height: h)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func title(w: CGFloat) -> some View {
        Text("Company founded")
            .mbText(.momentTitle)
            .foregroundStyle(LinearGradient(colors: [Color(hex: 0xFFFDF7), Color(hex: 0xEBDCBC)], startPoint: .top, endPoint: .bottom))
            .shadow(color: MB.brassHi.opacity(0.28), radius: 9)
            .multilineTextAlignment(.center)
            .frame(width: w - 60)
            .opacity(titleShown && !chromeOut ? 1 : 0)
            .accessibilityAddTraits(.isHeader)
            .accessibilityFocused($titleFocused)
    }

    private func card(_ s: Summary, width: CGFloat) -> some View {
        Color.clear
            .frame(width: width, height: cardHeight)
            .mbGlassCard()
            .overlay(alignment: .top) { dressing(s, width: width) }
            .opacity(cardShown ? 1 : 0)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(spoken(s))
    }

    private func dressing(_ s: Summary, width: CGFloat) -> some View {
        ZStack(alignment: .top) {
            MBCrestWell(art: .file("trade.\(s.tradeID)"), size: .s78, label: s.tradeName)
                .offset(y: -32)
            MBSeal(text: "Founded", feel: nil, cue: nil)
                .opacity(chromeOut ? 0 : 1)
                .offset(y: 7)
            Text(s.companyName)
                .mbText(.momentTitle)
                .foregroundStyle(LinearGradient(colors: [Color(hex: 0xFFFFFF), Color(hex: 0xF1E3C3)], startPoint: .top, endPoint: .bottom))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .mbLetterSet(nameProgress)
                .frame(width: width - 40)
                .offset(y: 54)
            Text("Start-up cost").mbText(.overline, color: MB.brass)
                .frame(width: width - 40)
                .offset(y: 112)
            MBRollingFigure(value: costShown, currency: s.currency, role: .displayFigure, kind: .cost, start: .zero, duration: 0.7)
                .offset(y: 126)
            underline.offset(y: 190)
            well(s, width: width).offset(y: cardHeight - 58 - 16)
        }
        .frame(width: width, height: cardHeight, alignment: .top)
    }

    private var underline: some View {
        let line = LinearGradient(
            colors: [.clear, MB.brass.opacity(0.8), MB.brassHi, Color(hex: 0xFFF8E4)],
            startPoint: .leading, endPoint: .trailing
        )
        return ZStack(alignment: .leading) {
            Rectangle().fill(line).frame(width: 270, height: 2).blur(radius: 5).opacity(0.75)
            Rectangle().fill(line).frame(width: 270, height: 2)
            MBFourPoint().fill(Color(hex: 0xFFF8E4))
                .frame(width: 14, height: 14)
                .offset(x: 270 - 7)
                .opacity(underlineShown ? 1 : 0)
        }
        .frame(width: 270, height: 14, alignment: .leading)
        .mask(alignment: .leading) {
            Rectangle().frame(width: underlineShown ? 290 : 0, height: 40)
        }
    }

    private func well(_ s: Summary, width: CGFloat) -> some View {
        VStack(spacing: 4) {
            HStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Your cash").mbText(.caption, color: MB.inkSoft)
                    MBRollingFigure(value: cashShown, currency: s.currency, role: .smallFigure, kind: .amount, start: .value(s.cashBefore), duration: 0.7)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                VStack(alignment: .trailing, spacing: 2) {
                    Text(s.cityName).mbText(.caption, color: MB.inkSoft).lineLimit(1)
                    Text(s.opensLine).mbText(.caption, color: MB.inkSoft).lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .padding(.horizontal, 14)
            .frame(width: width - 32, height: 58)
            .mbWell()
            if s.loan > 0 {
                Text("The bank lends " + moneyText(s.loan, s.currency) + ".")
                    .mbText(.caption, color: MB.inkSoft)
            }
        }
    }

    private func copy(_ s: Summary, w: CGFloat) -> some View {
        Text(styled(s))
            .multilineTextAlignment(.center)
            .frame(width: w - 2 * copyInset)
            .opacity(copyShown && !chromeOut ? 1 : 0)
    }

    private func styled(_ s: Summary) -> AttributedString {
        var out = AttributedString(s.companyName + " opens in " + s.cityName + ". " + moneyText(s.cashAfter, s.currency) + " stays in your account.")
        out.font = MBFont.font(.body, type).weight(.medium)
        out.foregroundColor = MB.inkSoft
        for run in [s.companyName, s.cityName, moneyText(s.cashAfter, s.currency)] {
            if let r = out.range(of: run) {
                out[r].font = MBFont.font(.bodyStrong, type)
                out[r].foregroundColor = MB.ink
            }
        }
        return out
    }

    private var continueButton: some View {
        Button {
            if center.engineReady { center.leave(store: store) }
        } label: {
            HStack(spacing: MB.Space.s) {
                Text("Continue")
                MBIconView(.arrowRight, size: 12, color: MB.brass)
                    .frame(width: 22, height: 22)
                    .overlay(Circle().strokeBorder(MB.brass, lineWidth: MB.Stroke.hair))
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(MBPrimaryButtonStyle(size: .large))
        .environment(\.mbButtonLoading, !center.engineReady)
        .disabled(!center.engineReady)
        .accessibilityIdentifier("founding-continue")
        .opacity(chromeOut ? 0 : 1)
    }

    private func travel() async {
        guard center.phase == .travelling else { return }
        withAnimation(MBMotion.fade) { chromeOut = true }
        withAnimation(MBMotion.exit) { gone = true }
        try? await Task.sleep(for: .milliseconds(420))
        MBHaptics.play(.close)
        center.landed()
    }

    private func moneyText(_ v: Double, _ currency: Currency) -> String {
        let p = MBMoneyFormat.parts(v, currency: currency, signed: false, short: false)
        return p.symbolTrails ? p.sign + p.digits + p.suffix + " " + p.symbol : p.sign + p.symbol + p.digits + p.suffix
    }

    private func spoken(_ s: Summary) -> String {
        let cost = MBMoneyFormat.parts(s.cost, currency: s.currency, signed: false, short: false).spoken
        let cash = MBMoneyFormat.parts(s.cashAfter, currency: s.currency, signed: false, short: false).spoken
        return "Company founded. \(s.companyName), \(s.tradeName) in \(s.cityName). Start-up cost \(cost). \(cash) stays in your account."
    }
}
