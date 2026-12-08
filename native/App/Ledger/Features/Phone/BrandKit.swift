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
}

struct BrandPayerMenu: View {
    var prefix: String = "Buying for"
    let choices: [BrandPayer]
    let selected: Int
    var fresh: Set<Int> = []
    let onPick: (Int) -> Void

    @Environment(GameStore.self) private var store
    @Environment(\.mbAccent) private var accent
    @State private var open = false

    private var current: BrandPayer? { choices.first { (c: BrandPayer) -> Bool in c.id == selected } ?? choices.first }

    var body: some View {
        if let current {
            if choices.count > 1 {
                Button {
                    MBHaptics.play(.tick)
                    open = true
                } label: { pill(current, chevron: true) }
                    .buttonStyle(MBPressStyle())
                    .accessibilityLabel("\(prefix): \(current.name)")
                    .accessibilityHint("Choose a company")
                    .accessibilityIdentifier("brand-payer-menu")
                    .mbSheet(isPresented: $open, title: prefix, detent: .fit) { list }
            } else {
                pill(current, chevron: false)
            }
        }
    }

    private func pill(_ payer: BrandPayer, chevron: Bool) -> some View {
        HStack(spacing: MB.Space.s) {
            Text(prefix + ":").mbText(.caption, color: MB.inkSoft)
            Text(payer.name).mbText(.name)
            if chevron {
                MBIconView(.chevron, size: MB.Icon.s, color: accent.color)
                    .rotationEffect(.degrees(90))
            }
            if choices.contains(where: { (c: BrandPayer) -> Bool in fresh.contains(c.id) }) { MBNewDot() }
        }
        .padding(.horizontal, MB.Space.m)
        .frame(minHeight: MB.Space.touch)
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbWell(radius: MB.Radius.control)
    }

    private var list: some View {
        VStack(spacing: MB.Space.xs) {
            ForEach(choices) { (choice: BrandPayer) in
                MBChoiceRow(title: choice.name, subtitle: subtitle(choice), trailing: cashText(choice), selected: choice.id == selected) {
                    pick(choice)
                }
                .opacity(choice.shortBy > 0 ? 0.5 : 1)
                .overlay(alignment: .topTrailing) {
                    if fresh.contains(choice.id) { MBNewDot().padding(MB.Space.s) }
                }
            }
        }
        .padding(.horizontal, MB.Space.page)
    }

    private func cashText(_ choice: BrandPayer) -> String {
        MBReceiptMoney.currency(choice.currencyCode, store)?.short(choice.cash) ?? ""
    }

    private func subtitle(_ choice: BrandPayer) -> String {
        guard let currency = MBReceiptMoney.currency(choice.currencyCode, store) else { return "" }
        if choice.shortBy > 0 { return "Needs " + currency.short(choice.shortBy) + " more" }
        return abs(choice.after - choice.cash) > 0.5 ? "After " + currency.short(choice.after) : ""
    }

    private func pick(_ choice: BrandPayer) {
        if choice.shortBy > 0 {
            MBSound.play(.refuse)
            if let currency = MBReceiptMoney.currency(choice.currencyCode, store) {
                store.show(choice.name + " needs " + currency.short(choice.shortBy) + " more", tone: "warn")
            }
            return
        }
        open = false
        guard choice.id != selected else { return }
        MBHaptics.play(.select)
        MBSound.play(.select)
        onPick(choice.id)
    }
}

struct BrandPayerChips: View {
    let choices: [BrandPayer]
    let selected: Int
    var fresh: Set<Int> = []
    let onPick: (Int) -> Void

    @Environment(GameStore.self) private var store
    @Environment(\.mbAccent) private var accent

    var body: some View {
        if choices.count > 1 {
            MBHScroll {
                ForEach(choices) { choice in card(choice) }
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
                    store.show(choice.name + " needs " + currency.short(choice.shortBy) + " more", tone: "warn")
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
            .mbCard(radius: MB.Radius.well, lift: .flat, tint: isSelected ? accent.color : nil)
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
    @ViewBuilder var footer: () -> Footer

    var body: some View {
        VStack(spacing: 0) {
            Color.clear
                .aspectRatio(1 / 0.42, contentMode: .fit)
                .overlay {
                    GeometryReader { geo in
                        BrandPhoto(source: source, size: geo.size, icon: fallbackIcon, iconSize: 32)
                    }
                }
                .clipped()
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

struct BrandPhoto: View {
    let source: ArtSource?
    let size: CGSize
    let icon: MBIcon
    var iconSize: CGFloat = 32

    var body: some View {
        ArtImage(source: source, size: size, shape: .rounded(0)) {
            ZStack {
                MB.well
                MBIconView(icon, size: iconSize, color: MB.inkSoft)
            }
            .frame(width: size.width, height: size.height)
        }
    }
}

struct BrandHero: View {
    let source: ArtSource?
    let fallbackIcon: MBIcon

    var body: some View {
        Color.clear
            .aspectRatio(1 / 0.72, contentMode: .fit)
            .overlay {
                GeometryReader { geo in
                    BrandPhoto(source: source, size: geo.size, icon: fallbackIcon, iconSize: 40)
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
            .clipShape(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous))
    }
}

enum BrandMoney {
    static func dateText(week: Int, day: Int) -> String { GameCalendar.dateString(week: week, dayOffset: day) }
}
