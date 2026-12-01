import SwiftUI
import Countries

enum MBOrderPhase: Equatable { case idle, working, filled(String), refused(String) }

struct MBOrderLine: Equatable, Identifiable {
    let id: String
    var label: String
    var amount: Double?
    var text: String?
}

struct MBOrderTicket<Extra: View>: View {
    typealias Phase = MBOrderPhase
    typealias Line = MBOrderLine

    var subject: String
    var crest: MBArtKey?
    var caption: String
    @Binding var amount: Double
    var range: ClosedRange<Double>?
    var step: Double
    var marks: [(Double, String)]
    var currencyCode: String
    var lines: [Line]
    var holdTitle: String
    var doneTitle: String
    var tone: MBHoldButton.Tone
    @Binding var phase: Phase
    var onHold: () async -> Phase
    var onFilled: ((String) -> Void)?
    @ViewBuilder var extra: () -> Extra

    @Environment(GameStore.self) private var store
    @Environment(\.mbMotion) private var motion
    @State private var lastMark: Bool?

    private var working: Bool { phase == .working }

    private var currency: Currency? {
        store.engine.map { ExchangeLive.currency(currencyCode, $0) }
    }

    private var filledText: String? {
        if case .filled(let t) = phase { return t }
        return nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.l) {
            header
            if let currency {
                MBRollingFigure(value: amount, currency: currency, role: .bigFigure, kind: .cost, feedback: false)
            }
            if let range {
                MBSlider(value: $amount, range: range, step: step, marks: marks.map { MBSliderMark(value: $0.0, label: $0.1) }, label: subject)
                    .disabled(working)
                    .onChange(of: amount) { _, v in crossing(v) }
            }
            extra().disabled(working)
            VStack(spacing: 0) {
                ForEach(Array(lines.enumerated()), id: \.element.id) { n, line in
                    if n > 0 { MBHairline() }
                    row(line)
                }
            }
            if case .refused(let why) = phase {
                Text(why).mbText(.caption, color: MB.loss)
                    .transition(.opacity)
                    .accessibilityIdentifier("order-ticket-refusal")
            }
            MBHoldButton(title: holdTitle, doneTitle: doneTitle, tone: tone, duration: 1.1, awaits: true, identifier: "order-ticket-hold") {
                phase = .working
                let result = await onHold()
                phase = result
                if case .filled = result { return true }
                return false
            }
            .disabled(working || filledText != nil)
        }
        .padding(MB.Space.l)
        .mbCard(lift: .flat)
        .overlay(alignment: .topTrailing) {
            if let text = filledText {
                MBSeal(text: "Filled")
                    .mbSealLand(true)
                    .offset(x: MB.Space.l / 2, y: -14)
                    .transition(.opacity)
                    .task(id: text) {
                        try? await Task.sleep(for: .milliseconds(900))
                        onFilled?(text)
                    }
            }
        }
        .animation(motion.reduceMotion ? MBMotion.fade : MBMotion.enter, value: phase)
        .opacity(working ? 0.4 : 1)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("order-ticket")
    }

    private var header: some View {
        HStack(spacing: MB.Space.m) {
            if let crest {
                MBCrestWell(art: crest, size: .s44, label: subject)
            } else {
                MBIconView(.chartUp, size: MB.Icon.m, color: MB.brass)
                    .frame(width: 44, height: 44)
                    .mbWell()
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(subject).mbText(.cardTitle).lineLimit(1)
                Text(caption).mbText(.caption, color: MB.inkSoft).lineLimit(2)
            }
            Spacer(minLength: 0)
        }
    }

    private func row(_ line: Line) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: MB.Space.m) {
            Text(line.label).mbText(.caption, color: MB.inkSoft)
            Spacer(minLength: MB.Space.s)
            if let value = line.amount, let currency {
                MBRollingFigure(value: value, currency: currency, role: .rowFigure, kind: .amount, feedback: false)
            } else if let text = line.text {
                Text(text).mbText(.caption).multilineTextAlignment(.trailing)
            }
        }
        .padding(.vertical, MB.Space.s)
        .accessibilityElement(children: .combine)
    }

    private func crossing(_ v: Double) {
        guard let mark = marks.first?.0 else { return }
        let above = v >= mark
        if let lastMark, lastMark != above { MBHaptics.play(.detent) }
        lastMark = above
    }
}

extension MBOrderTicket where Extra == EmptyView {
    init(subject: String, crest: MBArtKey?, caption: String, amount: Binding<Double>, range: ClosedRange<Double>?, step: Double,
         marks: [(Double, String)], currencyCode: String, lines: [Line], holdTitle: String, doneTitle: String,
         tone: MBHoldButton.Tone, phase: Binding<Phase>, onFilled: ((String) -> Void)? = nil, onHold: @escaping () async -> Phase) {
        self.init(subject: subject, crest: crest, caption: caption, amount: amount, range: range, step: step, marks: marks,
                  currencyCode: currencyCode, lines: lines, holdTitle: holdTitle, doneTitle: doneTitle, tone: tone, phase: phase,
                  onHold: onHold, onFilled: onFilled) { EmptyView() }
    }
}
