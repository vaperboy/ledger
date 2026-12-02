import SwiftUI
import GameCore

enum BrandPayResult: Equatable {
    case paid(MBReceiptSummary)
    case refused(String)
}

struct BrandPayBar: View {
    let total: Double
    let currencyCode: String
    let caption: String
    let holdTitle: String
    let blockedReason: String?
    let askBelow: Double
    let identifier: String
    var doneTitle: String = "Paid"
    let pay: @MainActor () async -> BrandPayResult

    @Environment(GameStore.self) private var store
    @State private var busy = false
    @State private var landed = false
    @State private var result: BrandPayResult?
    @State private var pulse = false
    @State private var resetToken = 0

    var body: some View {
        let currency = MBReceiptMoney.currency(currencyCode, store)
        VStack(spacing: MB.Space.s) {
            HStack {
                Text(caption).mbText(.caption)
                Spacer(minLength: MB.Space.s)
                if let currency {
                    MBMoney(amount: total, currency: currency, role: .cardFigure, kind: .cost)
                }
            }
            MBHoldButton(title: holdTitle, doneTitle: doneTitle, tone: .gold, duration: total < askBelow ? 0.8 : 1.1, identifier: identifier, action: run)
                .id(resetToken)
                .disabled(busy || blockedReason != nil)
                .overlay {
                    if let blockedReason {
                        Color.clear
                            .contentShape(Rectangle())
                            .onTapGesture {
                                MBSound.play(.refuse)
                                store.show(blockedReason, tone: "warn")
                            }
                    }
                }
        }
        .padding(.horizontal, MB.Space.page)
        .padding(.top, MB.Space.m)
        .background(alignment: .bottom) {
            LinearGradient(colors: [MB.ground.opacity(0), MB.ground], startPoint: .top, endPoint: .bottom)
                .frame(height: 24)
                .offset(y: -MB.Space.m)
                .allowsHitTesting(false)
        }
        .background(MB.ground)
        .scaleEffect(pulse ? 0.999 : 1)
    }

    private func run() {
        guard !busy else { return }
        busy = true
        landed = false
        result = nil
        withAnimation(MBMotion.reward, completionCriteria: .logicallyComplete) {
            pulse.toggle()
        } completion: {
            landed = true
            settle()
        }
        Task {
            let r = await pay()
            result = r
            settle()
        }
    }

    private func settle() {
        guard let result else { return }
        switch result {
        case .paid(let summary):
            guard landed else { return }
            MBReceiptCenter.shared.show(summary)
            busy = false
            self.result = nil
        case .refused(let why):
            if !why.isEmpty { store.show(why, tone: "bad") }
            busy = false
            self.result = nil
            withAnimation(MBMotion.exit) { resetToken += 1 }
        }
    }
}

struct BrandPayer: Equatable, Identifiable {
    let id: Int
    let name: String
    let cash: Double
    let after: Double
    let currencyCode: String
    let shortBy: Double
    let note: String
}

struct BrandPayerChips: View {
    let choices: [BrandPayer]
    let selected: Int
    var fresh: Set<Int> = []
    let onPick: (Int) -> Void

    @Environment(GameStore.self) private var store
    @Environment(\.mbAccent) private var accent
    @Namespace private var payer

    var body: some View {
        if choices.count > 1 {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: MB.Space.s) {
                    ForEach(choices) { choice in card(choice) }
                }
                .padding(.horizontal, MB.Space.page)
            }
        } else if let only = choices.first, let currency = MBReceiptMoney.currency(only.currencyCode, store) {
            MBRow(title: "Paid by " + only.name) {
                MBMoney(amount: only.cash, currency: currency, role: .smallFigure, kind: .amount)
            }
        }
    }

    private func card(_ choice: BrandPayer) -> some View {
        let isSelected = choice.id == selected
        let short = choice.shortBy > 0
        let currency = MBReceiptMoney.currency(choice.currencyCode, store)
        let shape = RoundedRectangle(cornerRadius: MB.Radius.well, style: .continuous)
        return Button {
            if short {
                MBSound.play(.refuse)
                if let currency {
                    store.show(choice.name + " needs " + MBMoneyFormat.parts(choice.shortBy, currency: currency, signed: false, short: false).spoken + " more", tone: "warn")
                }
            } else if !isSelected {
                MBHaptics.play(.select)
                MBSound.play(.select)
                onPick(choice.id)
            }
        } label: {
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                Text(choice.name).mbText(.name).lineLimit(1)
                Text("Cash").mbText(.micro, color: MB.inkSoft)
                if let currency {
                    MBRollingFigure(value: choice.cash, currency: currency, role: .smallFigure, kind: .amount, feedback: false)
                }
                if isSelected, let currency {
                    Text("After").mbText(.micro, color: MB.inkSoft)
                    MBRollingFigure(value: choice.after, currency: currency, role: .smallFigure, kind: .amount, feedback: false)
                }
                if short, let currency {
                    HStack(spacing: MB.Space.xs) {
                        Text("Needs").mbText(.micro, color: MB.caution)
                        MBMoney(amount: choice.shortBy, currency: currency, role: .smallFigure, kind: .amount)
                    }
                }
            }
            .padding(MB.Space.m)
            .frame(width: 168, alignment: .leading)
            .mbCard(radius: MB.Radius.well, lift: .flat)
            .background {
                if isSelected {
                    shape
                        .fill(LinearGradient(colors: [accent.color.opacity(0.20), accent.color.opacity(0.07)], startPoint: .top, endPoint: .bottom))
                        .matchedGeometryEffect(id: "payer", in: payer)
                }
            }
            .overlay {
                if isSelected { shape.strokeBorder(accent.color.opacity(0.34), lineWidth: 1) }
            }
            .overlay(alignment: .topTrailing) {
                if fresh.contains(choice.id) { MBNewDot().padding(MB.Space.s) }
            }
            .opacity(short ? 0.4 : 1)
        }
        .buttonStyle(MBPressStyle())
        .animation(MBMotion.pill, value: selected)
        .accessibilityLabel(choice.name)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

struct BrandPhotoCard<Footer: View>: View {
    let source: ArtSource?
    let kindLine: String
    let status: (text: String, state: MBStatusPill.State)?
    let fallbackIcon: MBIcon
    let photoID: String
    let namespace: Namespace.ID
    @ViewBuilder var footer: () -> Footer

    var body: some View {
        VStack(spacing: 0) {
            Color.clear
                .aspectRatio(1 / 0.42, contentMode: .fit)
                .overlay {
                    GeometryReader { geo in
                        ArtImage(source: source, size: geo.size, shape: .rounded(0)) {
                            MBIconView(fallbackIcon, size: 32, color: MB.inkFaint)
                                .frame(width: geo.size.width, height: geo.size.height)
                        }
                    }
                }
                .clipped()
                .matchedGeometryEffect(id: photoID, in: namespace, isSource: true)
                .overlay {
                    GeometryReader { geo in
                        MBPictureBand(art: nil, kind: kindLine, status: status, height: geo.size.height)
                    }
                }
            footer()
                .padding(MB.Space.l)
        }
        .mbCard()
        .clipShape(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous))
    }
}

struct BrandHero: View {
    let source: ArtSource?
    let photoID: String
    let namespace: Namespace.ID
    let fallbackIcon: MBIcon

    var body: some View {
        Color.clear
            .aspectRatio(1 / 0.72, contentMode: .fit)
            .overlay {
                GeometryReader { geo in
                    ArtImage(source: source, size: geo.size, shape: .rounded(0)) {
                        MBIconView(fallbackIcon, size: 40, color: MB.inkFaint)
                            .frame(width: geo.size.width, height: geo.size.height)
                    }
                }
            }
            .overlay {
                LinearGradient(stops: [
                    .init(color: MB.ground.opacity(0.10), location: 0),
                    .init(color: .clear, location: 0.4),
                    .init(color: MB.pictureShade, location: 1),
                ], startPoint: .top, endPoint: .bottom)
                .allowsHitTesting(false)
            }
            .matchedGeometryEffect(id: photoID, in: namespace, isSource: false)
            .clipShape(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous))
    }
}

enum BrandMoney {
    static func dateText(week: Int, day: Int) -> String { GameCalendar.dateString(week: week, dayOffset: day) }
}
