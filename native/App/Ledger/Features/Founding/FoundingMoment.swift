import SwiftUI
import Countries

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
    private let tagTop: CGFloat = 78
    private let titleTop: CGFloat = 113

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
    @State private var stageOut = false
    @State private var cardOut = false
    @State private var cardFrame: CGRect = .zero
    @State private var travelOffset: CGSize = .zero
    @State private var travelScale: CGSize = CGSize(width: 1, height: 1)
    @State private var screenSize: CGSize = .zero

    private var center: FoundingCenter { FoundingCenter.shared }

    var body: some View {
        if let s = center.moment {
            GeometryReader { geo in
                let w = geo.size.width
                let h = geo.size.height
                let cardTop = max(150, 160 + (h - 190 - 160 - cardHeight) / 2)
                ZStack(alignment: .top) {
                    backdrop(s, w: w, h: h, cardMid: cardTop + cardHeight / 2)
                        .opacity(stageOut ? 0 : 1)
                    MBTag(text: "Founded · " + s.dateText)
                        .padding(.top, tagTop)
                        .opacity(tagShown && !chromeOut ? 1 : 0)
                    title(w: w)
                        .padding(.top, titleTop)
                    MBGoldDust(layer: .front)
                        .opacity(chromeOut ? 0 : 1)
                        .allowsHitTesting(false)
                    card(s, width: w - 52)
                        .padding(.top, cardTop)
                    copy(s, w: w)
                        .padding(.top, cardTop + cardHeight + 18)
                    continueButton
                        .padding(.horizontal, MB.Space.stageSide)
                        .frame(maxHeight: .infinity, alignment: .bottom)
                        .padding(.bottom, MB.Space.stageFoot)
                }
                .frame(width: w, height: h, alignment: .top)
                .contentShape(Rectangle())
            }
            .ignoresSafeArea()
            .allowsHitTesting(center.phase != .travelling)
            .accessibilityAddTraits(.isModal)
            .onGeometryChange(for: CGSize.self) { $0.size } action: { screenSize = $0 }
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
            .foregroundStyle(LinearGradient(colors: [MB.foundingTitleTop, MB.foundingTitleBottom], startPoint: .top, endPoint: .bottom))
            .mbGlow(MB.brassHi.opacity(0.28), radius: 9)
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
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { cardFrame = $0 }
            .scaleEffect(travelScale)
            .offset(travelOffset)
            .opacity(cardShown && !cardOut ? 1 : 0)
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
                .foregroundStyle(LinearGradient(colors: [MB.foundingNameTop, MB.foundingNameBottom], startPoint: .top, endPoint: .bottom))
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
            colors: [.clear, MB.brass.opacity(0.8), MB.brassHi, MB.foundingSpark],
            startPoint: .leading, endPoint: .trailing
        )
        return ZStack(alignment: .leading) {
            Rectangle().fill(line).frame(width: 270, height: 2).mbBloom(5).opacity(0.75)
            Rectangle().fill(line).frame(width: 270, height: 2)
            MBFourPoint().fill(MB.foundingSpark)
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
        VStack(spacing: MB.Space.xs) {
            HStack(spacing: 0) {
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text("Your cash").mbText(.caption, color: MB.inkSoft)
                    MBRollingFigure(value: cashShown, currency: s.currency, role: .smallFigure, kind: .amount, start: .value(s.cashBefore), duration: 0.7)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                VStack(alignment: .trailing, spacing: MB.Space.xxs) {
                    Text(s.cityName).mbText(.caption, color: MB.inkSoft).lineLimit(1)
                    Text(s.opensLine).mbText(.caption, color: MB.inkSoft).lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .padding(.horizontal, MB.Space.m)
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
        out.font = MBFont.font(MBTextRole.body, type).weight(.medium)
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
        if reduceMotion {
            withAnimation(MBMotion.timed(.easeOut, 0.15)) { stageOut = true; cardOut = true }
            center.arrived()
            await MBMotion.sleep(0.15)
            MBHaptics.play(.close)
            center.landed()
            return
        }
        var target: CGRect? = center.targets[center.moment?.companyID ?? -1]
        var waited = 0
        while target == nil && waited < 8 {
            await MBMotion.sleep(0.05)
            waited += 1
            target = center.targets[center.moment?.companyID ?? -1]
        }
        guard cardFrame.width > 0, cardFrame.height > 0 else {
            center.arrived()
            center.landed()
            return
        }
        if let t = target {
            withAnimation(MBMotion.zoom) {
                travelOffset = CGSize(width: t.midX - cardFrame.midX, height: t.midY - cardFrame.midY)
                travelScale = CGSize(width: t.width / cardFrame.width, height: t.height / cardFrame.height)
            }
            withAnimation(MBMotion.timed(.linear, 0.3)) { stageOut = true }
            await MBMotion.sleep(0.42)
            center.arrived()
            withAnimation(MBMotion.timed(.easeOut, 0.15)) { cardOut = true }
            await MBMotion.sleep(0.15)
        } else {
            withAnimation(MBMotion.zoom) {
                travelOffset = CGSize(width: screenSize.width / 2 - cardFrame.midX, height: screenSize.height - cardFrame.midY)
                travelScale = CGSize(width: 0.2, height: 0.2)
            }
            withAnimation(MBMotion.timed(.linear, 0.3)) { stageOut = true }
            try? await Task.sleep(for: .milliseconds(290))
            withAnimation(MBMotion.timed(.easeIn, 0.13)) { cardOut = true }
            await MBMotion.sleep(0.13)
            center.arrived()
        }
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
