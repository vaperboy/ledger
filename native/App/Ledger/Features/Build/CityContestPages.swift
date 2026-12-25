import SwiftUI
import GameCore
import Countries
import Property
import Simulation

struct CityContestScreen: View {
    var contestID: String?
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online: OnlineSession?
    @State private var chosen: String?
    @State private var state: LoadState = .loading
    @State private var problem: String?
    @State private var working = false

    private enum LoadState { case loading, ready, unavailable }

    private var contest: CityRivalry? {
        let wanted: String? = chosen ?? contestID
        return CityNeighbours.shared.contests.first { $0.id == wanted }
    }

    var body: some View {
        MBScroll {
            VStack(spacing: MB.Space.m) {
                if let contest {
                    page(contest)
                } else if state == .ready {
                    list
                } else if state == .unavailable {
                    MBEmptyState.nothingYet(title: "Contests are not available yet.")
                } else {
                    BuildNote(text: "Looking for contests.")
                }
                if let problem { BuildNote(text: problem) }
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, MB.Space.page)
        }
        .mbScreen(title: title, subtitle: subtitle)
        .task { await load() }
        .accessibilityIdentifier("city-contest-page")
    }

    private var title: String {
        switch contest?.status {
        case .asked: return "A contest"
        case .running: return "Contest"
        case .done: return "Contest over"
        default: return "Contests"
        }
    }

    private var subtitle: String {
        guard let contest else { return "" }
        switch contest.status {
        case .asked: return contest.askedAt.map { "Answer within \(CityNeighbourWords.daysLeft($0 + 3 * 86_400)) days" } ?? ""
        case .running: return contest.myDays.map { "Day \(min(7, $0.count + 1)) of 7" } ?? ""
        case .done: return contest.myCompany ?? ""
        case .declined: return ""
        }
    }

    private func load() async {
        guard let online, online.isSignedIn else { state = .unavailable; return }
        state = await CityNeighbours.shared.loadContests(service: online.service) ? .ready : .unavailable
    }

    @ViewBuilder private var list: some View {
        let all: [CityRivalry] = CityNeighbours.shared.contests
        if all.isEmpty {
            MBEmptyState.nothingYet(title: "No contests yet. Open a business of the same kind near another, then ask from its place on the map.")
        } else {
            ForEach(all) { (c: CityRivalry) in
                Button { chosen = c.id } label: {
                    MBRow(title: c.theirCompany ?? c.them ?? "Another shop", subtitle: status(c), chevron: true) {
                        Text("\(c.myGuests) : \(c.theirGuests)").mbText(.rowFigure, color: MB.ink)
                    }
                }
                .buttonStyle(MBRowButtonStyle())
                .accessibilityIdentifier("city-contest-\(c.id)")
            }
        }
    }

    private func status(_ c: CityRivalry) -> String {
        switch c.status {
        case .asked: return c.asked ? "Asks you to a contest" : "Waiting for an answer"
        case .running: return "Running"
        case .done: return c.won == true ? "You won" : "Over"
        case .declined: return "Declined"
        }
    }

    @ViewBuilder private func page(_ c: CityRivalry) -> some View {
        switch c.status {
        case .asked: invitation(c)
        case .running: score(c)
        case .done: result(c)
        case .declined: BuildNote(text: "This contest was declined.")
        }
    }

    private func sides(_ c: CityRivalry, mine: String, theirs: String, mineFigure: String? = nil, theirFigure: String? = nil) -> some View {
        HStack(alignment: .top, spacing: MB.Space.m) {
            side(c, name: mine, who: "You", figure: mineFigure, color: MB.gain)
            if mineFigure == nil { Text("against").mbFace(14, 800, MB.brass).padding(.top, MB.Space.l) }
            side(c, name: theirs, who: c.them ?? "", figure: theirFigure, color: MB.ink)
        }
    }

    private func side(_ c: CityRivalry, name: String, who: String, figure: String?, color: Color) -> some View {
        VStack(spacing: MB.Space.xs) {
            logo(c, mine: who == "You")
            if let figure { Text(figure).mbFace(34, 800, color, .figure).lineLimit(1).minimumScaleFactor(0.5) }
            Text(name).mbFace(14, 800, MB.ink).lineLimit(2).multilineTextAlignment(.center)
            if figure == nil { Text(who).mbFace(12, 500, MB.inkSoft) }
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    private func logo(_ c: CityRivalry, mine: Bool) -> some View {
        let own: Int? = mine ? companyID(c) : nil
        let logoID: String = own.flatMap { id in store.engine?.companyLogoID(companyID: id) } ?? ""
        let style: (theme: String, badge: String)? = own.flatMap { id in store.engine?.companyStyle(companyID: id) }
        return LogoTile(logoID: logoID, tradeID: c.trade, hue: style?.theme ?? "", mark: style?.badge ?? "", size: 64)
    }

    @ViewBuilder private func invitation(_ c: CityRivalry) -> some View {
        if let town = town(c) {
            CityPlacePicture(read: store.cityMapSummary(town)?.read?.place(c.mine), height: 120).frame(maxWidth: .infinity).accessibilityHidden(true)
        }
        sides(c, mine: c.myCompany ?? "Your shop", theirs: c.theirCompany ?? "Their shop")
        Text("Who gets most guests?").mbFace(24, 800, MB.ink, .title).multilineTextAlignment(.center)
        Text(c.asked ? "\(c.them ?? "A player") asks you to a contest of one game week, about a real day."
                     : "Waiting for \(c.them ?? "the other player") to answer.")
            .mbFace(14, 500, MB.inkSoft).multilineTextAlignment(.center)
        VStack(spacing: 0) {
            CityNeighbourFacts(icon: .group, title: "The server counts the guests", detail: "Nobody can type in their own number")
            MBHairline()
            CityNeighbourFacts(icon: .tag, title: "Your price matters", detail: "Cheap brings 15% more, dear 15% fewer")
            MBHairline()
            CityNeighbourFacts(icon: .star, title: "Winner gets a window sticker", detail: "It stays up for 4 weeks. No money changes hands")
        }
        if c.asked {
            HStack(spacing: MB.Space.s) {
                Button("No thanks") { answer(c, accept: false) }
                    .buttonStyle(MBSecondaryButtonStyle(size: .large))
                    .accessibilityIdentifier("city-contest-decline")
                Button("Accept") { answer(c, accept: true) }
                    .buttonStyle(MBPrimaryButtonStyle())
                    .accessibilityIdentifier("city-contest-accept")
            }
            .disabled(working)
        }
    }

    @ViewBuilder private func score(_ c: CityRivalry) -> some View {
        sides(c, mine: c.myCompany ?? "Your shop", theirs: c.theirCompany ?? "Their shop", mineFigure: c.myGuests.formatted(), theirFigure: c.theirGuests.formatted())
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            let gap: Int = c.myGuests - c.theirGuests
            Text(gap == 0 ? "You are level" : gap > 0 ? "You lead by \(gap.formatted()) guests" : "You are \((-gap).formatted()) guests behind").mbFace(15, 800, MB.ink)
            Text("\(max(0, 7 - (c.myDays?.count ?? 0))) of 7 days left." + (c.endsAt.map { " Ends \(CityNeighbourWords.when($0))." } ?? "")).mbFace(12, 500, MB.inkSoft)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        CityContestBars(mine: c.myDays ?? [], theirs: c.theirDays ?? [], them: c.them ?? "Them")
        let price: Int = c.myPrice ?? 0
        CityNeighbourFacts(icon: .tag, title: "Your prices: \(price < 0 ? "cheap" : price > 0 ? "dear" : "normal")",
                           detail: price < 0 ? "Cheap prices bring more guests" : "Cheaper would bring more guests")
        if let id = companyID(c) {
            Button("See my \(store.engine.map { $0.cityServiceTradeName(c.trade).lowercased() } ?? "business")") { store.openCompany(id) }
                .buttonStyle(MBPrimaryButtonStyle())
                .accessibilityIdentifier("city-contest-company")
        }
    }

    @ViewBuilder private func result(_ c: CityRivalry) -> some View {
        let won: Bool = c.won == true
        let level: Bool = c.myGuests == c.theirGuests
        if won { CitySticker() }
        Text(won ? "You won" : level ? "It ended level" : "They had more guests").mbFace(30, 800, MB.ink, .title).multilineTextAlignment(.center)
        if won, let until = c.stickerUntil {
            Text("The sticker is in your window until \(CityNeighbourWords.when(until)). Everyone who passes can see it.").mbFace(14, 500, MB.inkSoft).multilineTextAlignment(.center)
        }
        HStack(alignment: .top) {
            figure(c.myGuests.formatted(), "your guests")
            figure(c.theirGuests.formatted(), c.theirCompany ?? "their guests")
            figure((c.myGuests - c.theirGuests).formatted(.number.sign(strategy: .always(includingZero: false))), "the gap")
        }
        if won, c.hasSticker(now: Date().timeIntervalSince1970) {
            CityNeighbourFacts(icon: .star, title: "On the map", detail: "\(c.myCompany ?? "Your business") wears the sticker")
        }
        HStack(spacing: MB.Space.s) {
            Button("Ask again") { again(c) }
                .buttonStyle(MBSecondaryButtonStyle(size: .large))
                .disabled(working)
                .accessibilityIdentifier("city-contest-again")
            if let town = town(c) {
                Button(store.isBehind(.cityPlace(countryCode: town.countryCode, cityID: town.cityID, placeID: c.mine)) ? "Back to the place" : "See the place") { store.push(.cityPlace(countryCode: town.countryCode, cityID: town.cityID, placeID: c.mine)) }
                    .buttonStyle(MBPrimaryButtonStyle())
                    .accessibilityIdentifier("city-contest-map")
            }
        }
    }

    private func figure(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(value).mbFace(19, 800, MB.ink, .figure).lineLimit(1).minimumScaleFactor(0.6)
            Text(label).mbFace(11, 600, MB.inkSoft).lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func town(_ c: CityRivalry) -> CityKey? {
        store.engine?.state.cityRecord(placeID: c.mine).flatMap { store.cityKey(of: $0.ref)?.key }
    }

    private func companyID(_ c: CityRivalry) -> Int? {
        store.engine?.state.cityRecord(placeID: c.mine)?.usedBy
    }

    private func answer(_ c: CityRivalry, accept: Bool) {
        guard let online else { return }
        working = true
        Task {
            do {
                _ = try await online.service.cityContestAnswer(id: c.id, accept: accept)
                MBHaptics.play(accept ? .outcomeGood : .tick)
                _ = await CityNeighbours.shared.loadContests(service: online.service)
                chosen = c.id
                problem = nil
            } catch {
                problem = CityNeighbourWords.refusal(error)
            }
            working = false
        }
    }

    private func again(_ c: CityRivalry) {
        guard let online else { return }
        working = true
        Task {
            do {
                let made = try await online.service.cityContestAsk(mine: c.mine, theirs: c.theirs)
                _ = await CityNeighbours.shared.loadContests(service: online.service)
                chosen = made.id
                problem = nil
            } catch {
                problem = CityNeighbourWords.refusal(error)
            }
            working = false
        }
    }
}

struct CityContestBars: View {
    var mine: [Int]
    var theirs: [Int]
    var them: String

    var body: some View {
        let top: Int = max(1, (mine + theirs).max() ?? 1)
        VStack(alignment: .leading, spacing: MB.Space.s) {
            ViewThatFits(in: .horizontal) {
                HStack {
                    Text("Guests each day").mbFace(14, 800, MB.ink)
                    Spacer(minLength: MB.Space.s)
                    legend("You", MB.brass)
                    legend(them, MB.loss)
                }
                VStack(alignment: .leading, spacing: MB.Space.xs) {
                    Text("Guests each day").mbFace(14, 800, MB.ink)
                    legend("You", MB.brass)
                    legend(them, MB.loss)
                }
            }
            HStack(alignment: .bottom, spacing: MB.Space.s) {
                ForEach(0..<7, id: \.self) { (day: Int) in
                    VStack(spacing: MB.Space.xs) {
                        HStack(alignment: .bottom, spacing: MB.Space.xxs) {
                            bar(day < mine.count ? mine[day] : 0, top: top, color: MB.brass)
                            bar(day < theirs.count ? theirs[day] : 0, top: top, color: MB.loss)
                        }
                        .frame(height: 96, alignment: .bottom)
                        Text("Day \(day + 1)").mbFace(11, 600, MB.inkSoft).lineLimit(1).minimumScaleFactor(0.6)
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Day \(day + 1): you \(day < mine.count ? mine[day] : 0), \(them) \(day < theirs.count ? theirs[day] : 0)")
                }
            }
        }
    }

    private func legend(_ name: String, _ colour: Color) -> some View {
        HStack(spacing: MB.Space.xxs) {
            Circle().fill(colour).frame(width: 8, height: 8).accessibilityHidden(true)
            Text(name).mbFace(12, 700, MB.ink)
        }
    }

    private func bar(_ value: Int, top: Int, color: Color) -> some View {
        RoundedRectangle(cornerRadius: MB.Space.xxs, style: .continuous)
            .fill(color)
            .frame(maxWidth: .infinity)
            .frame(height: max(MB.Space.xxs, 96 * CGFloat(value) / CGFloat(top)))
    }
}

struct CitySticker: View {
    var body: some View {
        ZStack {
            ForEach(0..<20, id: \.self) { (i: Int) in
                Circle().fill(MB.brassHi)
                    .frame(width: 28, height: 28)
                    .offset(y: -64)
                    .rotationEffect(.degrees(Double(i) * 18))
            }
            Circle().fill(MB.brassHi).frame(width: 136, height: 136)
            Circle().fill(MB.brassInk).frame(width: 112, height: 112)
            VStack(spacing: MB.Space.xs) {
                MBIconView(.cafe, size: MB.Icon.l, color: MB.brassHi)
                Text("MOST GUESTS").mbFace(12, 800, MB.brassPale)
                Text("this week").mbFace(11, 600, MB.brassHi)
            }
            .dynamicTypeSize(...DynamicTypeSize.xLarge)
        }
        .frame(width: 160, height: 160)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Window sticker: most guests this week")
    }
}
