import SwiftUI
import GameCore

enum GroupAddDestination: String, Identifiable, Hashable {
    case newCompany, market, franchise
    var id: String { rawValue }
    var route: NavRoute? {
        switch self {
        case .newCompany: return .newCompany
        case .market: return nil
        case .franchise: return .franchises
        }
    }
}

struct GroupAddMenu: View {
    var onPick: (GroupAddDestination) -> Void
    var only: [GroupAddDestination] = [.newCompany, .market, .franchise]

    var body: some View {
        VStack(spacing: MB.Space.s) {
            if only.contains(.newCompany) { tile(.newCompany, art: "bakery", base: 0xC9674A, title: "Start a new company", line: "Any trade, any city", id: "group-add-company") }
            if only.contains(.market) { tile(.market, art: "gym", base: 0xC08A3E, title: "Buy a company", line: "See what players are selling", id: "group-add-buy") }
            if only.contains(.franchise) { tile(.franchise, art: "courier", base: 0x4F8F6A, title: "Take a franchise", line: "A known brand, for a share of your sales", id: "group-add-franchise") }
        }
    }

    private func tile(_ d: GroupAddDestination, art: String, base: UInt32, title: String, line: String, id: String) -> some View {
        Button { MBHaptics.play(.tick); onPick(d) } label: {
            HStack(spacing: MB.Space.m) {
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(title).mbText(.cardFigure, color: TradeTint.ink)
                    Text(line).mbText(.caption, color: TradeTint.soft)
                }
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: MB.Space.s)
                MBArt(EmpireArt.trade(art), contentMode: .fit)
                    .frame(width: 60, height: 60)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, MB.Space.l)
            .padding(.vertical, MB.Space.s)
            .frame(maxWidth: .infinity, minHeight: 76, alignment: .leading)
            .background(TradeTint.pale(base).color)
            .clipShape(RoundedRectangle(cornerRadius: MB.Radius.stage, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(MBScalePressStyle(scale: 0.98))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(id)
    }
}
