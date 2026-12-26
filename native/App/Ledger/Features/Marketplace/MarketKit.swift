import SwiftUI

struct MarketPageTitle: View {
    let title: String
    var line: String = ""
    var mark: ClockMark? = nil
    var tone: Color = MB.inkSoft

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            Text(title)
                .marketSerif(26)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            if !line.isEmpty {
                HStack(alignment: .firstTextBaseline, spacing: MB.Space.xs) {
                    if let mark { ClockMarkView(mark: mark, color: tone) }
                    Text(line).marketType(14, 400, tone).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

struct MarketLine: View {
    let label: String
    let value: String
    var tint: Color = MB.ink
    var strong = false

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
            Text(label)
                .marketType(14, strong ? 600 : 400, strong ? MB.ink : MB.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: MB.Space.s)
            Text(value)
                .marketType(strong ? 18 : 15, 700, tint)
                .monospacedDigit()
                .multilineTextAlignment(.trailing)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, MB.Space.m)
        .accessibilityElement(children: .combine)
    }
}

struct MarketLines<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        MBRowStack(inset: 0) { content }
    }
}

struct MarketThingHead: View {
    var source: ArtSource?
    var icon: MBIcon
    var place: PlacePictureKey? = nil
    let title: String
    var lines: [String] = []
    var note: String = ""
    var noteMark: ClockMark? = nil
    var noteTone: Color = MB.inkSoft

    var body: some View {
        HStack(alignment: .center, spacing: MB.Space.l) {
            MarketThumb(source: source, icon: icon, width: 90, height: 90, place: place)
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text(title).marketSerif(20).fixedSize(horizontal: false, vertical: true)
                ForEach(lines.filter { (l: String) -> Bool in !l.isEmpty }, id: \.self) { (l: String) in
                    Text(l).marketType(14, 400, MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                }
                if !note.isEmpty {
                    HStack(alignment: .firstTextBaseline, spacing: MB.Space.xs) {
                        if let noteMark { ClockMarkView(mark: noteMark, color: noteTone) }
                        Text(note).marketType(14, 400, noteTone).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }
}

struct MarketNote: View {
    let text: String
    var tone: Color = MB.inkSoft

    var body: some View {
        Text(text)
            .marketType(13, 400, tone)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity)
    }
}

private struct MarketBottom<Buttons: View>: ViewModifier {
    let buttons: Buttons
    @Environment(\.mbPalette) private var palette

    func body(content: Content) -> some View {
        content.safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: MB.Space.s) { buttons }
                .frame(maxWidth: .infinity)
                .padding(.horizontal, MB.Space.page)
                .padding(.top, MB.Space.s)
                .padding(.bottom, MB.Space.xs)
                .background(palette.ground)
        }
    }
}

extension View {
    func marketBottom<Buttons: View>(@ViewBuilder _ buttons: () -> Buttons) -> some View {
        modifier(MarketBottom(buttons: buttons()))
    }
}

private struct MarketDashedLine: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.midY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        return p
    }
}

struct MarketPriceStepper: View {
    let text: String
    let typed: String
    var identifier: String = "market-price"
    let lower: () -> Void
    let raise: () -> Void
    let enter: (Double) -> Void
    @State private var typing = false
    @State private var draft = ""
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: MB.Space.m) {
            MBRoundButton(icon: .minus, label: "Lower price", size: 44) { done(); lower() }
                .accessibilityIdentifier("mk-price-down")
            VStack(spacing: MB.Space.xxs) {
                if typing {
                    TextField("", text: $draft)
                        .keyboardType(.decimalPad)
                        .multilineTextAlignment(.center)
                        .focused($focused)
                        .mbText(.displayFigure, color: MB.ink)
                        .accessibilityLabel("Price")
                        .accessibilityIdentifier(identifier + "-field")
                } else {
                    Button {
                        MBHaptics.play(.tick)
                        draft = typed
                        typing = true
                        focused = true
                    } label: {
                        Text(text).mbText(.displayFigure, color: MB.ink).lineLimit(1).minimumScaleFactor(0.5)
                    }
                    .buttonStyle(MBPressStyle())
                    .accessibilityHint("Tap the number to type it")
                    .accessibilityIdentifier(identifier)
                }
                MarketDashedLine()
                    .stroke(MB.brass.opacity(0.5), style: StrokeStyle(lineWidth: MB.Stroke.icon, dash: [6, 4]))
                    .frame(height: 2)
                    .frame(maxWidth: 160)
                    .accessibilityHidden(true)
            }
            .frame(maxWidth: .infinity)
            MBRoundButton(icon: .plus, label: "Raise price", size: 44) { done(); raise() }
                .accessibilityIdentifier("mk-price-up")
        }
        .onChange(of: focused) { _, on in
            if !on { done() }
        }
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                if typing {
                    Spacer()
                    Button("Done") { done() }.accessibilityIdentifier("keyboard-done")
                }
            }
        }
    }

    private func done() {
        guard typing else { return }
        typing = false
        focused = false
        let cleaned: String = draft.replacingOccurrences(of: ",", with: ".").filter { (c: Character) -> Bool in c.isNumber || c == "." }
        if let value = Double(cleaned), value > 0 { enter(value) }
    }
}

struct MarketAskRange: View {
    let value: Double
    let range: ClosedRange<Double>
    let market: Double
    let money: (Double) -> String
    var lowWord = "sells fast"
    var highWord = "waits long"
    var label = "Asking price"
    var identifier = "trade-price"
    let set: (Double) -> Void

    var body: some View {
        VStack(spacing: MB.Space.xs) {
            MBSlider(value: Binding(get: { value }, set: { (v: Double) in set(v) }), range: range,
                     step: max(0.01, (range.upperBound - range.lowerBound) / 200), marks: [], label: label)
                .accessibilityIdentifier(identifier)
            HStack(alignment: .top, spacing: MB.Space.s) {
                end(money(range.lowerBound), lowWord, .leading)
                Button {
                    MBHaptics.play(.select)
                    set(market)
                } label: {
                    Text("Market price")
                        .marketType(13, 700, MB.brass)
                        .padding(.horizontal, MB.Space.m)
                        .frame(minHeight: MB.Space.touch)
                        .overlay(Capsule().strokeBorder(abs(value - market) < 0.005 ? MB.brass : Color.clear, lineWidth: MB.Stroke.hair))
                        .contentShape(Rectangle())
                }
                .buttonStyle(MBPressStyle())
                .accessibilityIdentifier("trade-price-market")
                end(money(range.upperBound), highWord, .trailing)
            }
        }
    }

    private func end(_ figure: String, _ word: String, _ side: HorizontalAlignment) -> some View {
        VStack(alignment: side, spacing: 0) {
            Text(figure).marketType(13, 700).lineLimit(1).minimumScaleFactor(0.6)
            Text(word).marketType(12, 400, MB.inkSoft).lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: side == .leading ? .leading : .trailing)
        .accessibilityElement(children: .combine)
    }
}
