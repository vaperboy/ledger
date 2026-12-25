import SwiftUI
import Property

struct ProfileCompanyTile: Identifiable, Equatable {
    var id: Int
    var name: String
    var logoID: String
    var tradeID: String
    var hue: String
    var mark: String
}

struct ProfileGround: View {
    var worn: [String: String]
    var showsBackdrop: Bool

    var body: some View {
        ZStack(alignment: .top) {
            Color(hex: LookContrast.ground)
            if showsBackdrop {
                PlayerBackdrop(worn: worn)
                    .overlay { shade }
                    .frame(height: 340)
            }
        }
        .ignoresSafeArea()
    }

    private var shade: some View {
        LinearGradient(stops: [.init(color: Color(hex: LookContrast.ground, opacity: 0.68), location: 0),
                               .init(color: Color(hex: LookContrast.ground, opacity: 0.62), location: 0.22),
                               .init(color: Color(hex: LookContrast.ground, opacity: 0.1), location: 0.42),
                               .init(color: Color(hex: LookContrast.ground, opacity: 0.16), location: 0.7),
                               .init(color: Color(hex: LookContrast.ground), location: 1)], startPoint: .top, endPoint: .bottom)
    }
}

enum ProfileWords {
    static func line(level: Int?, title: String, country: String) -> String {
        var parts: [String] = []
        if let level { parts.append("Level \(level)") }
        if !title.isEmpty { parts.append(title) }
        if !country.isEmpty { parts.append(country) }
        return parts.joined(separator: ", ")
    }
}

struct ProfileFront<Buttons: View, Rest: View>: View {
    var data: PlayerCardData
    var line: String
    var onName: (() -> Void)? = nil
    var founder: Bool = false
    var rankPosition: Int? = nil
    var companies: [ProfileCompanyTile] = []
    var openCompany: (Int) -> Void = { _ in }
    @ViewBuilder var buttons: () -> Buttons
    @ViewBuilder var rest: () -> Rest
    @Environment(\.dynamicTypeSize) private var type
    @ScaledMetric(relativeTo: .caption) private var tileTextWidth: CGFloat = 92

    static var figureWidth: CGFloat { 156 }
    static var plateWidth: CGFloat { 184 }
    private var lift: CGFloat { 26 }
    private var overlap: CGFloat { 34 }

    var body: some View {
        VStack(spacing: 0) {
            hero
            plate
                .overlay(alignment: .trailing) {
                    if let tier = CityFunderBadge.Tier(rawValue: data.funder) { FunderMedal(tier: tier, size: 26).allowsHitTesting(false) }
                }
                .padding(.top, -lift).zIndex(1)
            panel.padding(.top, -overlap)
        }
    }

    private var hero: some View {
        ZStack(alignment: .top) {
            PlayerFigureArt(look: data.avatar, width: Self.figureWidth)
                .frame(maxWidth: .infinity)
            PlayerEmblem(worn: data.worn, size: 40)
                .padding(.trailing, MB.Space.stageFoot)
                .padding(.top, MB.Space.s)
                .frame(maxWidth: .infinity, alignment: .trailing)
            if founder {
                MBSeal(text: "Founder")
                    .padding(MB.Space.m)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    @ViewBuilder private var plate: some View {
        if let onName {
            Button { MBHaptics.play(.tick); onName() } label: {
                NamePlateFace(name: data.name, worn: data.worn, width: Self.plateWidth).contentShape(Rectangle())
            }
            .buttonStyle(MBPressStyle())
            .accessibilityLabel(data.name + ", rename")
            .accessibilityIdentifier("rename-" + data.name)
        } else {
            NamePlateFace(name: data.name, worn: data.worn, width: Self.plateWidth)
                .accessibilityAddTraits(.isHeader)
        }
    }

    private var panel: some View {
        VStack(spacing: MB.Space.s) {
            heading
            figures
            badges
            tiles
            buttons()
            rest()
        }
        .padding(.horizontal, MB.Space.page)
        .padding(.top, overlap + MB.Space.xxs)
        .padding(.bottom, MB.Space.page)
        .frame(maxWidth: .infinity)
        .background {
            UnevenRoundedRectangle(topLeadingRadius: MB.Radius.stage, bottomLeadingRadius: 0, bottomTrailingRadius: 0, topTrailingRadius: MB.Radius.stage,
                                   style: .continuous)
                .fill(Color(hex: LookContrast.ground, opacity: 0.96))
        }
    }

    private var heading: some View {
        VStack(spacing: 0) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: MB.Space.s) { levelLine; rank }
                VStack(spacing: 0) { levelLine; rank }
            }
            if !data.username.isEmpty {
                Text(data.username).mbText(.caption, color: MB.inkSoft)
            }
        }
    }

    @ViewBuilder private var levelLine: some View {
        if !line.isEmpty {
            Text(line).mbText(.body, color: MB.ink).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder private var rank: some View {
        if let rankPosition {
            Text("Rank #\(rankPosition)").mbText(.caption, color: MB.brass).accessibilityIdentifier("player-rank-position")
        }
    }

    @ViewBuilder private var figures: some View {
        if !data.figures.isEmpty {
            let layout: AnyLayout = type.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: MB.Space.s))
                : AnyLayout(HStackLayout(alignment: .top, spacing: MB.Space.s))
            layout {
                ForEach(data.figures) { (f: PlayerCardFigure) in figure(f) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func figure(_ f: PlayerCardFigure) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(f.title).mbText(.caption, color: MB.inkSoft)
            Text(f.value).mbText(.cardFigure, color: MB.ink).monospacedDigit().lineLimit(1).minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var badges: some View {
        if !PlayerBadgeLine.isEmpty(hallOfFame: data.hallOfFame, supporter: data.supporter, badges: data.exclusiveBadges, badgeTexts: data.badgeTexts) {
            HStack(spacing: MB.Space.s) {
                Text("Badges").mbText(.body, color: MB.ink)
                Spacer(minLength: MB.Space.s)
                PlayerBadgeLine(hallOfFame: data.hallOfFame, supporter: data.supporter, badges: data.exclusiveBadges, badgeTexts: data.badgeTexts)
            }
        }
    }

    @ViewBuilder private var tiles: some View {
        if !companies.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: MB.Space.s) {
                    ForEach(companies) { (c: ProfileCompanyTile) in tile(c) }
                }
            }
        }
    }

    private func tile(_ c: ProfileCompanyTile) -> some View {
        let look: CompanyLook = CompanyLook.of(hue: c.hue, tradeID: c.tradeID)
        return Button { MBHaptics.play(.tick); openCompany(c.id) } label: {
            VStack(spacing: MB.Space.xxs) {
                RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous)
                    .fill(LinearGradient(colors: [look.top, look.bottom], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: 80, height: 44)
                    .overlay { LogoTile(logoID: c.logoID, tradeID: c.tradeID, hue: c.hue, mark: c.mark, size: 32) }
                Text(c.name).mbText(.caption, color: MB.ink).multilineTextAlignment(.center).lineLimit(2)
                    .minimumScaleFactor(0.75).fixedSize(horizontal: false, vertical: true)
                    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            }
            .frame(width: min(tileTextWidth, 132))
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityLabel(c.name)
        .accessibilityIdentifier("profile-company-\(c.id)")
    }
}

struct CardSeenRow: View {
    var data: PlayerCardData
    var line: String
    var value: String

    var body: some View {
        HStack(spacing: MB.Space.m) {
            thumb
            VStack(alignment: .leading, spacing: 0) {
                Text(data.name).mbText(.rowFigure, color: MB.ink).lineLimit(1)
                Text(line).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: MB.Space.s)
            if !value.isEmpty { Text(value).mbText(.rowFigure, color: MB.ink).monospacedDigit() }
        }
        .frame(minHeight: 64)
        .accessibilityElement(children: .combine)
    }

    private var thumb: some View {
        ZStack(alignment: .bottom) {
            PlayerBackdrop(worn: data.worn)
            PlayerFigureArt(look: data.avatar, width: 44)
        }
        .frame(width: 46, height: 46)
        .clipShape(RoundedRectangle(cornerRadius: MB.Radius.thumb, style: .continuous))
        .accessibilityHidden(true)
    }
}
