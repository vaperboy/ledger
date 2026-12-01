import SwiftUI

struct MBReceiptLine: Equatable, Identifiable, Sendable {
    let id: String
    let name: String
    let amount: Double
}

struct MBReceiptSummary: Equatable, Identifiable, Sendable {
    var id: String { reference + dateText }
    let app: PhoneApp
    let brand: String
    let lines: [MBReceiptLine]
    let total: Double
    let totalCaption: String
    let currencyCode: String
    let dateText: String
    let reference: String
    let targetID: String

    init(app: PhoneApp, brand: String, lines: [MBReceiptLine], total: Double, totalCaption: String = "Paid now",
         currencyCode: String = "", dateText: String = "", reference: String, targetID: String) {
        self.app = app
        self.brand = brand
        self.lines = lines
        self.total = total
        self.totalCaption = totalCaption
        self.currencyCode = currencyCode
        self.dateText = dateText
        self.reference = reference
        self.targetID = targetID
    }

    func with(currencyCode: String, dateText: String) -> MBReceiptSummary {
        MBReceiptSummary(app: app, brand: brand, lines: lines, total: total, totalCaption: totalCaption,
                         currencyCode: currencyCode, dateText: dateText, reference: reference, targetID: targetID)
    }
}

@MainActor @Observable
final class MBReceiptCenter {
    static let shared = MBReceiptCenter()

    private(set) var current: MBReceiptSummary?
    private(set) var targets: [String: CGRect] = [:]
    private var waiting: MBReceiptSummary?

    func show(_ s: MBReceiptSummary) {
        if current == nil { current = s } else { waiting = s }
    }

    func dismiss() {
        current = nil
        if let next = waiting {
            waiting = nil
            current = next
        }
    }

    func setTarget(_ id: String, frame: CGRect) {
        targets[id] = frame
    }
}

extension View {
    func mbReceiptTarget(_ id: String) -> some View {
        onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { MBReceiptCenter.shared.setTarget(id, frame: $0) }
    }
}

struct MBReceiptHost: View {
    private let center = MBReceiptCenter.shared
    @State private var shown = false
    @State private var leaving = false
    @State private var token = 0

    var body: some View {
        ZStack {
            if let s = center.current {
                MB.scrim.ignoresSafeArea()
                    .opacity(shown && !leaving ? 1 : 0)
                    .contentShape(Rectangle())
                    .onTapGesture { leave(token) }
                MBReceipt(summary: s)
                    .opacity(shown && !leaving ? 1 : 0)
                    .scaleEffect(leaving ? 0.96 : (shown ? 1 : 0.96))
                    .offset(y: shown ? 0 : 24)
                    .onTapGesture { leave(token) }
            }
        }
        .allowsHitTesting(center.current != nil)
        .onChange(of: center.current?.id) { _, id in
            guard id != nil else { return }
            token += 1
            shown = false
            leaving = false
            let mine = token
            withAnimation(MBMotion.enter) { shown = true }
            let wait = UIAccessibility.isVoiceOverRunning ? 7.0 : 3.5
            DispatchQueue.main.asyncAfter(deadline: .now() + wait * TestHooks.shared.slow) { leave(mine) }
        }
    }

    private func leave(_ mine: Int) {
        guard mine == token, center.current != nil, !leaving else { return }
        withAnimation(MBMotion.fade) {
            leaving = true
        } completion: {
            center.dismiss()
        }
    }
}

struct MBReceipt: View {
    let summary: MBReceiptSummary
    @Environment(GameStore.self) private var store

    private var currency: Currency? { store.engine.map { BrandMoney.currency(summary.currencyCode, in: $0) } }

    var body: some View {
        VStack(spacing: MB.Space.m) {
            HStack(spacing: MB.Space.m) {
                MBAppIcon(app: summary.app, size: 44, badge: nil)
                Text(summary.brand).mbText(.name)
                Spacer(minLength: 0)
            }
            MBSeal(text: "Paid", feel: .sealThud, cue: .till)
            VStack(spacing: MB.Space.s) {
                ForEach(summary.lines) { line in
                    HStack {
                        Text(line.name).mbText(.caption, color: MB.inkSoft)
                        Spacer(minLength: MB.Space.s)
                        if let currency { MBMoney(amount: line.amount, currency: currency, role: .smallFigure, kind: .cost) }
                    }
                }
            }
            MBHairline()
            VStack(spacing: MB.Space.xs) {
                Text(summary.totalCaption).mbText(.caption)
                if let currency { MBMoney(amount: summary.total, currency: currency, role: .bigFigure, kind: .cost) }
            }
            Text(summary.dateText + " \u{00B7} Ref " + summary.reference).mbText(.micro, color: MB.inkFaint)
        }
        .padding(MB.Space.l)
        .frame(width: 300)
        .mbGlassCard()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Paid " + summary.total.formatted() + " to " + summary.brand)
        .accessibilityIdentifier("receipt")
        .onAppear {
            AccessibilityNotification.Announcement("Paid to " + summary.brand).post()
        }
    }
}
