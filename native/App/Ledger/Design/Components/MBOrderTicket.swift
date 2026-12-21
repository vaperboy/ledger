import SwiftUI
import GameCore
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
    var tone: MBConfirmButton.Tone
    @Binding var phase: Phase
    var onHold: () async -> Phase
    var onFilled: ((String) -> Void)?
    var figureFormat: ((Double) -> String)?
    var figureKind: MBMoney.Kind
    var sealText: String?
    var blockedReason: String?
    @ViewBuilder var extra: () -> Extra

    @Environment(GameStore.self) private var store

    init(subject: String, crest: MBArtKey? = nil, caption: String, amount: Binding<Double>, range: ClosedRange<Double>?, step: Double,
         marks: [(Double, String)] = [], currencyCode: String, lines: [Line], holdTitle: String, doneTitle: String,
         tone: MBConfirmButton.Tone, phase: Binding<Phase>, onHold: @escaping () async -> Phase, onFilled: ((String) -> Void)? = nil,
         figureFormat: ((Double) -> String)? = nil, figureKind: MBMoney.Kind = .cost, sealText: String? = "Filled",
         blockedReason: String? = nil, @ViewBuilder extra: @escaping () -> Extra) {
        self.subject = subject
        self.crest = crest
        self.caption = caption
        _amount = amount
        self.range = range
        self.step = step
        self.marks = marks
        self.currencyCode = currencyCode
        self.lines = lines
        self.holdTitle = holdTitle
        self.doneTitle = doneTitle
        self.tone = tone
        _phase = phase
        self.onHold = onHold
        self.onFilled = onFilled
        self.figureFormat = figureFormat
        self.figureKind = figureKind
        self.sealText = sealText
        self.blockedReason = blockedReason
        self.extra = extra
    }

    private var currency: Currency? {
        guard let e = store.engine else { return nil }
        guard let c = e.data.countries.countries.first(where: { (x: Country) -> Bool in x.currencyCode == currencyCode }) else { return e.homeCurrency }
        return Currency(country: c, rates: e.context.rates(e.state))
    }

    private var working: Bool { phase == .working }

    private var filled: Bool {
        if case .filled = phase { return true }
        return false
    }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            header
            figure
            if let range, range.upperBound > range.lowerBound {
                MBSlider(value: $amount, range: range, step: step, marks: marks.map { (m: (Double, String)) -> MBSliderMark in MBSliderMark(value: m.0, label: m.1) }, label: subject)
                    .disabled(working || filled)
            }
            extra().disabled(working || filled)
            if !lines.isEmpty { linesView }
            message
        }
        .padding(MB.Space.l)
        .mbCard(lift: .flat)
        .overlay(alignment: .topTrailing) {
            if filled, let sealText {
                MBSeal(text: sealText).mbSealLand(true).offset(x: 8, y: -14)
            }
        }
        .mbSheetFooter { footer }
        .accessibilityElement(children: .contain)
    }

    private var header: some View {
        HStack(spacing: MB.Space.m) {
            if let crest {
                CompanyCrest(art: crest, size: .s44, label: subject)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(subject).mbText(.cardTitle, color: MB.ink)
                Text(caption).mbText(.caption, color: MB.inkSoft)
            }
            Spacer(minLength: 0)
        }
    }

    @ViewBuilder private var figure: some View {
        if let figureFormat {
            MBRollingFigure(value: amount, format: figureFormat).mbText(.bigFigure)
        } else if let currency {
            MBRollingFigure(value: amount, currency: currency, role: .bigFigure, kind: figureKind)
        }
    }

    private var linesView: some View {
        VStack(spacing: 0) {
            ForEach(Array(lines.enumerated()), id: \.element.id) { (i: Int, l: Line) in
                if i > 0 { MBHairline() }
                HStack {
                    Text(l.label).mbText(.caption, color: MB.inkSoft)
                    Spacer(minLength: MB.Space.s)
                    if let a = l.amount, let currency {
                        MBRollingFigure(value: a, currency: currency, role: .rowFigure)
                    } else if let t = l.text {
                        Text(t).mbText(.caption, color: MB.ink)
                    }
                }
                .padding(.vertical, MB.Space.s)
            }
        }
    }

    @ViewBuilder private var message: some View {
        if case .refused(let why) = phase {
            Text(why).mbText(.caption, color: MB.loss).fixedSize(horizontal: false, vertical: true)
        } else if let blockedReason {
            Text(blockedReason).mbText(.caption, color: MB.caution).fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder private var footer: some View {
        if working {
            Button(holdTitle) {}
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                .environment(\.mbButtonLoading, true)
                .disabled(true)
        } else {
            MBConfirmButton(title: holdTitle, doneTitle: doneTitle, tone: tone, action: land).direct()
                .disabled(blockedReason != nil || filled)
        }
    }

    private func land() {
        KeyboardDismiss.hide()
        phase = .working
        Task { @MainActor in
            let result: Phase = await onHold()
            phase = result
            guard case .filled(let text) = result, let onFilled else { return }
            try? await Task.sleep(for: .milliseconds(900))
            onFilled(text)
        }
    }
}

extension MBOrderTicket where Extra == EmptyView {
    init(subject: String, crest: MBArtKey? = nil, caption: String, amount: Binding<Double>, range: ClosedRange<Double>?, step: Double,
         marks: [(Double, String)] = [], currencyCode: String, lines: [Line], holdTitle: String, doneTitle: String,
         tone: MBConfirmButton.Tone, phase: Binding<Phase>, onFilled: ((String) -> Void)? = nil, onHold: @escaping () async -> Phase) {
        self.init(subject: subject, crest: crest, caption: caption, amount: amount, range: range, step: step, marks: marks,
                  currencyCode: currencyCode, lines: lines, holdTitle: holdTitle, doneTitle: doneTitle, tone: tone, phase: phase,
                  onHold: onHold, onFilled: onFilled) { EmptyView() }
    }
}
