import SwiftUI
import Property

struct FunderProfileSection: View {
    var playerID: String? = nil
    @State private var badge: CityFunderBadge?
    @Environment(GameStore.self) private var store

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            if let badge {
                HStack(alignment: .firstTextBaseline) {
                    Text(badge.tier.map { FundingWords.funderTitle($0) } ?? "Funder badge").mbText(.cardTitle, color: MB.ink).accessibilityAddTraits(.isHeader)
                    Spacer(minLength: MB.Space.s)
                    if badge.given > 0 {
                        Text("\(store.compact(Double(badge.given))) to \(badge.projects == 1 ? "1 project" : "\(badge.projects) projects")").mbText(.caption, color: MB.inkSoft)
                    }
                }
                HStack(spacing: MB.Space.s) {
                    ForEach(CityFunderBadge.Tier.allCases, id: \.self) { (t: CityFunderBadge.Tier) in tile(t, badge) }
                }
                if let next = badge.next, let needed = badge.threshold(next), needed > 0 {
                    Text("Next: \(FundingWords.tier(next)), \(store.compact(Double(needed - badge.given))) to go").mbText(.caption, color: MB.ink)
                    MBProgressBar(fraction: Double(badge.given) / Double(needed), height: 6)
                }
                if playerID == nil {
                    NavigationLink { FundingListScreen() } label: {
                        MBRow(title: "Projects to fund", chevron: true, leading: { MBIconView(.building, size: MB.Icon.m, color: MB.brass) }, trailing: { EmptyView() })
                    }
                    .buttonStyle(MBRowButtonStyle())
                    .accessibilityIdentifier("profile-funding")
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .task(id: playerID) {
            badge = try? await CityShared.shared.service.fundingBadge(player: playerID)
            if playerID == nil, let badge { FunderShared.shared.keep(badge) }
        }
    }

    private func tile(_ tier: CityFunderBadge.Tier, _ badge: CityFunderBadge) -> some View {
        let needed: Int = badge.threshold(tier) ?? 0
        let earned: Bool = badge.given >= needed && needed > 0
        return VStack(spacing: MB.Space.xxs) {
            FunderMedal(tier: tier, size: 34, earned: earned)
            Text(FundingWords.tier(tier)).mbText(.caption, color: MB.ink)
            Text(store.compact(Double(needed))).mbText(.micro, color: MB.inkSoft).lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, MB.Space.s)
        .background(RoundedRectangle(cornerRadius: MB.Radius.stage, style: .continuous).fill(MBInk(MB.well)))
        .overlay(RoundedRectangle(cornerRadius: MB.Radius.stage, style: .continuous).strokeBorder(MB.brass, lineWidth: badge.tier == tier ? 1.5 : 0))
        .accessibilityElement(children: .combine)
    }
}

struct FunderCompanyBlock: View {
    var badge: CityFunderBadge
    @Environment(GameStore.self) private var store

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            if let tier = badge.tier {
                HStack(spacing: MB.Space.m) {
                    FunderMedal(tier: tier, size: 36)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(FundingWords.funderTitle(tier)).mbText(.name, color: MB.ink)
                        Text("\(badge.name ?? "A player"), its owner, gave \(store.amount(Double(badge.given)))").mbText(.caption, color: MB.inkSoft)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                }
                .padding(MB.Space.m)
                .background(RoundedRectangle(cornerRadius: MB.Radius.stage, style: .continuous).fill(MBInk(MB.well)))
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("company-funder")
            }
            if let helped = badge.helped, !helped.isEmpty {
                Text("Helped to build").mbText(.cardTitle, color: MB.ink).accessibilityAddTraits(.isHeader)
                ForEach(helped) { (h: CityFunderBadge.Helped) in
                    MBRow(title: h.label, subtitle: state(h), leading: { FundingPicture(kind: h.kind, height: 40).frame(width: 52) },
                          trailing: { Text(store.amount(Double(h.amount))).mbText(.name, color: MB.ink) })
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func state(_ h: CityFunderBadge.Helped) -> String {
        guard let at = h.readyAt else { return FundingWords.city(h.cityID) }
        return at <= Date().timeIntervalSince1970 ? "Opened \(Date(timeIntervalSince1970: at).formatted(.dateTime.day().month(.wide)))" : "Being built"
    }
}
