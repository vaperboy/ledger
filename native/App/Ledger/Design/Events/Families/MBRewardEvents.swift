import Foundation
import GameCore
import Events
import Businesses
import Simulation

@MainActor
enum MBRewardEvents {
    static func build(_ row: EventRow, _ src: MBEventSource, _ ctx: MBEventContext) -> MBEvent? {
        switch (row, src) {
        case (.trophy, .celebration(let c)): return trophy(c, ctx)
        case (.netWorthThreshold, .celebration(let c)): return threshold(c, ctx)
        case (.levelUp, .celebration(let c)): return levelUp(c, ctx)
        case (.newRank, .celebration(let c)): return newRank(c, ctx)
        case (.featureUnlocked, .unlock(let p)), (.companyFeatureUnlocked, .unlock(let p)): return unlock(row, p, ctx)
        case (.ladderGoal, .celebration(let c)): return goal(row, c, ctx)
        case (.ambition, .celebration(let c)): return ambition(c, ctx)
        case (.richList, .message(let m)): return richList(row, m, ctx, seal: nil, headline: "On the rich list", feel: .figureLand, sound: .figureLand)
        case (.richListTopTen, .message(let m)): return richList(row, m, ctx, seal: "Top ten", headline: "Top ten", feel: .sealThud, sound: .stamp)
        case (.businessAwards, .message(let m)): return awards(m, ctx)
        case (.top50, .message(let m)): return top50(m, ctx)
        case (.firstYear, .message(let m)): return firstYear(m, ctx)
        case (.prizeClaimed, .notice(_, let text, _, _)): return prize(text, ctx)
        case (.luxuryAcquired, .luxury(let name, let price, let itemID)): return luxury(name, price, itemID, ctx)
        default: return nil
        }
    }

    static func rollParts(_ reward: String) -> (prefix: String, value: Int, suffix: String)? {
        let chars: [Character] = Array(reward)
        guard let start = chars.firstIndex(where: { $0.isNumber }) else { return nil }
        var end: Int = start
        while end < chars.count, chars[end].isNumber || chars[end] == "," || chars[end] == "." { end += 1 }
        while end > start, !chars[end - 1].isNumber { end -= 1 }
        let digits: String = String(chars[start..<end]).replacingOccurrences(of: ",", with: "")
        guard !digits.contains("."), let v = Int(digits) else { return nil }
        return (String(chars[..<start]), v, String(chars[end...]))
    }

    private static func leadingNumber(_ s: String) -> Int? {
        let digits = s.drop { !$0.isNumber }.prefix { $0.isNumber }
        return Int(digits)
    }

    private static func trophy(_ c: Celebration, _ ctx: MBEventContext) -> MBEvent {
        var e = MBEventKit.base(.trophy, id: "cele-\(c.id)", ctx)
        e.title = c.title
        e.text = c.detail
        let entries = Trophies.entries(ctx.engine.state)
        let entry = entries.first { $0.name == c.title }
        let reached = entries.filter { $0.reachedWeek != nil }.count
        var m = MBMomentContent()
        m.tag = MBEventKit.tag("Won", ctx)
        m.headline = "Trophy earned"
        m.leftName = c.title
        m.centerArt = entry.map { .cell(sheet: "trophies", cell: ArtLibrary.trophyKey(id: $0.id, group: $0.group)) }
        m.figureLabel = rollParts(c.reward) == nil ? "Trophies won" : "Reward"
        if let parts = rollParts(c.reward) {
            m.figure = .count(parts.value, unit: parts.suffix)
        } else {
            m.figure = .count(reached, unit: "of \(entries.count) trophies")
        }
        m.wellLeft = "Trophies"
        m.wellRight = "\(reached) of \(entries.count)"
        m.copy = c.detail
        m.landFeel = .rewardRise
        m.landSounds = [.reward]
        e.moment = m
        return e
    }

    private static func threshold(_ c: Celebration, _ ctx: MBEventContext) -> MBEvent {
        var e = MBEventKit.base(.netWorthThreshold, id: "cele-\(c.id)", ctx)
        e.title = c.title
        e.text = c.detail
        var m = MBMomentContent()
        m.tag = MBEventKit.tag("Milestone", ctx)
        m.headline = c.title
        m.leftName = ctx.engine.state.player.name
        let profile = ProfileLocal.shared
        m.centerArt = profile.hasAvatar ? .avatarHead(lookHash: profile.avatar.hashValue) : nil
        m.figureLabel = "Net worth"
        m.figure = .money(ctx.engine.netWorth.total, currencyCode: MBEventKit.code(ctx.engine.homeCurrency))
        m.wellLeft = "Next"
        m.wellRight = ctx.engine.homeCurrency.amount(ctx.engine.milestoneProgress.next)
        m.copy = c.detail
        m.landFeel = .figureLand
        m.landSounds = [.figureLand]
        e.moment = m
        return e
    }

    private static func levelUp(_ c: Celebration, _ ctx: MBEventContext) -> MBEvent {
        var e = MBEventKit.base(.levelUp, id: "cele-\(c.id)", ctx)
        e.title = c.title
        e.text = c.detail
        e.painting = nil
        let n = leadingNumber(c.title) ?? 0
        let unlocks = FeatureUnlocks.unlocks(atLevel: n).map { $0.title } + LevelRewards.skins(at: n).map { LevelRewards.skinName($0) }
        var m = MBMomentContent()
        m.tag = MBEventKit.tag("Level", ctx)
        m.headline = levelHeadline(FeatureUnlocks.unlocks(atLevel: n).first?.title, level: c.title)
        m.centerText = "\(n)"
        m.figureLabel = "Level reached"
        m.figure = .level(n)
        m.perLine = CardCatalog.levelRewards.first { $0.level == n }.flatMap { CardCatalog.def($0.defID)?.name }
        let reward: LevelRewards.Reward? = LevelRewards.reward(at: n)
        m.rewardGold = reward?.gold
        m.rewardOutfit = reward?.outfit.flatMap { GoldCosmetics.isDrawn($0) ? $0 : nil }
        m.wellLeft = unlocks.isEmpty ? "Reward" : "Unlocks"
        m.wellRight = unlocks.isEmpty ? "Gold for reaching it" : unlocks.joined(separator: ", ")
        m.copy = c.detail
        m.landFeel = .rewardRise
        m.landSounds = [.reward]
        e.moment = m
        return e
    }

    static func levelHeadline(_ unlock: String?, level: String) -> String {
        guard let unlock, !unlock.hasPrefix("Franchise ") else { return level }
        let plural: Bool = unlock.hasSuffix("s") || unlock.hasPrefix("More ")
        return unlock + (plural ? " are" : " is") + " open to you"
    }

    static func rankHeadline(_ name: String) -> String {
        let first: String = name.split(separator: " ").first.map(String.init) ?? ""
        return first.isEmpty ? "Well done" : "Well done, " + first
    }

    private static func newRank(_ c: Celebration, _ ctx: MBEventContext) -> MBEvent {
        var e = MBEventKit.base(.newRank, id: "cele-\(c.id)", ctx)
        e.title = c.title
        e.text = c.detail
        var m = MBMomentContent()
        m.tag = MBEventKit.tag("Rank", ctx)
        m.headline = rankHeadline(ctx.engine.state.player.name)
        m.centerText = nil
        let title: String = c.reward.hasPrefix("Title: ") ? String(c.reward.dropFirst(7)) : c.title
        m.figureLabel = "New rank"
        m.figure = .words(title)
        if let rank = PlayerRanks.all.first(where: { (r: PlayerRanks.Rank) -> Bool in r.title == title }), let reward = LevelRewards.reward(at: rank.level) {
            m.rewardGold = reward.gold
            m.rewardOutfit = reward.outfit.flatMap { GoldCosmetics.isDrawn($0) ? $0 : nil }
        }
        m.wellLeft = "Next"
        if let at = PlayerRanks.all.firstIndex(where: { (r: PlayerRanks.Rank) -> Bool in r.title == title }) {
            m.term = MBMomentContent.Term(done: at + 1, total: PlayerRanks.all.count)
            m.wellLeft = "Rank \(at + 1) of \(PlayerRanks.all.count)"
        }
        m.wellRight = c.detail.hasPrefix("Next: ") ? "Next: " + String(c.detail.dropFirst(6)) : c.detail
        m.copy = ""
        m.landFeel = .rewardRise
        m.landSounds = [.reward]
        e.moment = m
        return e
    }

    private static func unlock(_ row: EventRow, _ p: UnlockPrompt, _ ctx: MBEventContext) -> MBEvent {
        var e = MBEventKit.base(row, id: "unlock-\(p.id)", ctx)
        e.title = "\(p.title) unlocked"
        e.text = p.hint.isEmpty ? p.line : p.line + " " + p.hint
        e.lead = row == .companyFeatureUnlocked ? .crest(MBEventKit.companyCrest(ctx, p.companyID), greyed: false) : .glyph(.unlock)
        e.companyID = p.companyID
        if !p.target.isEmpty {
            e.choices = [MBEventChoice(title: "Take me there", id: 0, style: .primary, action: .unlock(p))]
        }
        e.feel = .rewardRise
        e.sound = .reward
        UserDefaults.standard.set(true, forKey: "ledger.unlockRim." + p.featureID)
        return e
    }

    private static func goal(_ row: EventRow, _ c: Celebration, _ ctx: MBEventContext) -> MBEvent {
        var e = MBEventKit.base(row, id: "cele-\(c.id)", ctx)
        e.tone = .good
        e.text = c.title + " · " + c.detail
        e.feel = .stamp
        e.sound = .outcomeGood
        return e
    }

    private static func ambition(_ c: Celebration, _ ctx: MBEventContext) -> MBEvent {
        var e = MBEventKit.base(.ambition, id: "cele-\(c.id)", ctx)
        e.goldEdge = true
        e.title = c.title
        e.text = c.detail + (c.reward.isEmpty ? "" : " · " + c.reward)
        e.feel = .rewardRise
        e.sound = .reward
        return e
    }

    private static func richList(_ row: EventRow, _ m: Message, _ ctx: MBEventContext, seal: String?, headline: String, feel: MBFeel, sound: MBSoundCue) -> MBEvent {
        var e = MBEventKit.base(row, id: "msg-\(m.id)", ctx)
        e.title = m.title
        e.text = ctx.engine.displayText(m.body, companyID: m.companyID)
        if let seal { e.seal = seal }
        var c = MBMomentContent()
        c.tag = MBEventKit.tag("Rich list", ctx)
        c.headline = headline
        c.leftName = ctx.engine.state.player.name
        c.figureLabel = "Rank"
        c.figure = .rank(ctx.engine.state.rest["rich57"]?["r"].int ?? 100)
        c.copy = e.text
        c.landFeel = feel
        c.landSounds = [sound]
        e.moment = c
        return e
    }

    private static func awards(_ m: Message, _ ctx: MBEventContext) -> MBEvent {
        var e = MBEventKit.base(.businessAwards, id: "msg-\(m.id)", ctx)
        e.title = m.title
        e.text = ctx.engine.displayText(m.body, companyID: m.companyID)
        let won = Awards.years(ctx.engine.state).last?.results.filter { $0.won } ?? []
        guard let first = won.first else { return e }
        func page(_ r: Awards.Result, _ index: Int) -> MBMomentContent {
            var p = MBMomentContent()
            p.tag = MBEventKit.tag("Awards", ctx)
            p.headline = Awards.name(r.kind)
            p.leftName = r.company
            p.figureLabel = "Award"
            p.figure = .count(index + 1, unit: "of \(won.count)")
            p.copy = r.why
            p.landFeel = .rewardRise
            p.landSounds = [.reward]
            return p
        }
        var c = page(first, 0)
        c.pages = won.dropFirst().prefix(2).enumerated().map { page($0.element, $0.offset + 1) }
        c.closingList = won.dropFirst(3).map { Awards.name($0.kind) + " · " + $0.company }
        e.moment = c
        return e
    }

    private static func top50(_ m: Message, _ ctx: MBEventContext) -> MBEvent {
        var e = MBEventKit.base(.top50, id: "msg-\(m.id)", ctx)
        e.lead = .glyph(.trophy)
        e.title = m.title
        e.text = ctx.engine.displayText(m.body, companyID: m.companyID)
        e.feel = .rewardRise
        e.sound = .reward
        return e
    }

    private static func firstYear(_ m: Message, _ ctx: MBEventContext) -> MBEvent {
        var e = MBEventKit.base(.firstYear, id: "msg-\(m.id)", ctx)
        e.title = m.title
        e.text = ctx.engine.displayText(m.body, companyID: m.companyID)
        e.companyID = m.companyID
        var c = MBMomentContent()
        c.tag = MBEventKit.tag("First year", ctx)
        c.headline = "First year"
        c.leftName = ctx.engine.state.company(m.companyID)?.name ?? ""
        c.centerArt = MBEventKit.companyCrest(ctx, m.companyID)
        c.figureLabel = "Profit since opening"
        let profit = ctx.engine.state.company(m.companyID).map { PeriodTotals.profit($0.activity.total) } ?? 0
        c.figure = .money(profit, currencyCode: MBEventKit.code(MBEventKit.currency(ctx, companyID: m.companyID)))
        c.copy = m.title
        c.landFeel = .figureLand
        c.landSounds = [.figureLand]
        e.moment = c
        return e
    }

    private static func prize(_ text: String, _ ctx: MBEventContext) -> MBEvent {
        var e = MBEventKit.base(.prizeClaimed, id: "note-" + MBEventKit.stableID(text) + "-\(ctx.engine.state.week)", ctx)
        e.text = text
        let cur = ctx.engine.homeCurrency
        e.amount = MBEventKit.amount(in: text, currency: cur)
        e.currencyCode = MBEventKit.code(cur)
        e.feel = .rewardRise
        e.sound = .reward
        return e
    }

    private static func luxury(_ name: String, _ price: String, _ itemID: String?, _ ctx: MBEventContext) -> MBEvent {
        var e = MBEventKit.base(.luxuryAcquired, id: "ui-" + UUID().uuidString, ctx)
        e.title = name
        e.text = price
        e.painting = nil
        let cur = ctx.engine.homeCurrency
        e.amount = MBEventKit.amount(in: price, currency: cur)
        e.currencyCode = MBEventKit.code(cur)
        var m = MBMomentContent()
        m.tag = MBEventKit.tag("Acquired", ctx)
        m.headline = name
        m.centerArt = itemID.map { .file("luxury." + $0) }
        m.figureLabel = "Price"
        if let amount = e.amount {
            m.figure = .money(amount, currencyCode: MBEventKit.code(cur))
        }
        m.wellLeft = "Now in your vault"
        m.wellRight = ""
        m.landFeel = .sealThud
        m.landSounds = [.stamp]
        e.moment = m
        return e
    }

    private static func sample(_ row: EventRow, title: String, text: String, _ fill: @escaping @MainActor (inout MBEvent) -> Void) -> MBEventSample {
        MBEventSample(row: row, name: "ev." + row.rawValue) {
            let spec = MBEventCatalog.spec(row)
            var e = MBEvent(id: "sample-" + row.rawValue, level: spec.level, family: .reward, title: title, text: text)
            e.row = row
            e.feel = spec.feel
            e.sound = spec.sound
            e.layout = spec.layout
            e.seal = spec.seal
            e.painting = spec.painting.flatMap { MBEventCatalog.paintingExists($0) ? $0 : nil }
            e.lead = .glyph(spec.glyph ?? .trophy)
            e.crest = .file("trade.cafe")
            fill(&e)
            return e
        }
    }

    private static func momentContent(_ tag: String, _ headline: String, copy: String, feel: MBFeel, sound: MBSoundCue) -> MBMomentContent {
        var m = MBMomentContent()
        m.tag = tag + " · 14 Mar"
        m.headline = headline
        m.copy = copy
        m.landFeel = feel
        m.landSounds = [sound]
        return m
    }

    static let samples: [MBEventSample] = [
        sample(.trophy, title: "First Million", text: "Reached a net worth of one million.") {
            var m = momentContent("Won", "Trophy earned", copy: "Reached a net worth of one million.", feel: .rewardRise, sound: .reward)
            m.leftName = "First Million"
            m.figureLabel = "Reward"
            m.figure = .count(5, unit: "of 40 trophies")
            m.wellLeft = "Trophies"
            m.wellRight = "5 of 40"
            $0.moment = m
        },
        sample(.netWorthThreshold, title: "£1,000,000 net worth", text: "Albion Ltd has carried you past one million.") {
            var m = momentContent("Milestone", "£1,000,000 net worth", copy: "Albion Ltd has carried you past one million.", feel: .figureLand, sound: .figureLand)
            m.leftName = "Alex"
            m.figureLabel = "Net worth"
            m.figure = .money(1_004_200, currencyCode: "GBP")
            m.wellLeft = "Next"
            m.wellRight = "£5,000,000"
            $0.moment = m
        },
        sample(.levelUp, title: "Level 12", text: "Your career moves up a level.") {
            var m = momentContent("Level", "Level 12", copy: "Your career moves up a level.", feel: .rewardRise, sound: .reward)
            m.centerText = "12"
            m.figureLabel = "Level reached"
            m.figure = .level(12)
            m.perLine = "Slate card"
            m.wellLeft = "Unlocks"
            m.wellRight = "Marketing, Insurance"
            $0.moment = m
        },
        sample(.featureUnlocked, title: "Marketing unlocked", text: "Advertise to bring in more customers.") {
            $0.lead = .glyph(.unlock)
        },
        sample(.companyFeatureUnlocked, title: "Franchise unlocked", text: "Albion Ltd can now open franchise units.") {
            $0.lead = .crest(.file("trade.cafe"), greyed: false)
        },
        sample(.newRank, title: "Operator", text: "You are now an Operator.") {
            var m = momentContent("Rank", "Operator", copy: "You are now an Operator.", feel: .rewardRise, sound: .reward)
            m.perLine = "Slate card"
            m.wellLeft = "Next"
            m.wellRight = "Director"
            $0.moment = m
        },
        sample(.ladderGoal, title: "", text: "Reach level 10 · Goal complete") {
            $0.tone = .good
        },
        sample(.ambition, title: "Own three companies", text: "Ambition met · Gold card") {
            $0.goldEdge = true
        },
        sample(.richList, title: "On the rich list", text: "You are number 87 among the richest people in the UK.") {
            var m = momentContent("Rich list", "On the rich list", copy: "You are number 87 among the richest people in the UK.", feel: .figureLand, sound: .figureLand)
            m.leftName = "Alex"
            m.figureLabel = "Rank"
            m.figure = .rank(87)
            $0.moment = m
        },
        sample(.richListTopTen, title: "Top ten", text: "You are now number 9 on the rich list.") {
            var m = momentContent("Rich list", "Top ten", copy: "You are now number 9 on the rich list.", feel: .sealThud, sound: .stamp)
            m.leftName = "Alex"
            m.figureLabel = "Rank"
            m.figure = .rank(9)
            $0.moment = m
        },
        sample(.businessAwards, title: "Business awards", text: "Albion Ltd won four awards.") {
            @MainActor func page(_ i: Int, _ name: String, _ why: String) -> MBMomentContent {
                var p = momentContent("Awards", name, copy: why, feel: .rewardRise, sound: .reward)
                p.leftName = "Albion Ltd"
                p.figureLabel = "Award"
                p.figure = .count(i, unit: "of 4")
                return p
            }
            var m = page(1, "Business of the year", "Highest revenue growth in the region.")
            m.pages = [
                page(2, "Employer of the year", "Lowest staff turnover in your trade."),
                page(3, "Best rated business", "Four and a half stars from every branch.")
            ]
            m.closingList = ["Fastest growing · Albion Ltd"]
            $0.moment = m
        },
        sample(.top50, title: "You are in the top 50", text: "Albion Ltd ranks 41st by revenue.") {
            $0.lead = .glyph(.trophy)
        },
        sample(.firstYear, title: "Albion Ltd completes its first year", text: "Albion Ltd completes its first year") {
            var m = momentContent("First year", "First year", copy: "Albion Ltd completes its first year", feel: .figureLand, sound: .figureLand)
            m.leftName = "Albion Ltd"
            m.centerArt = .file("trade.cafe")
            m.figureLabel = "Profit since opening"
            m.figure = .money(48_300, currencyCode: "GBP")
            $0.moment = m
        },
        sample(.weeklyRecord, title: "Best week yet", text: "£12,400 profit.") { _ in },
        sample(.prizeClaimed, title: "", text: "Prize claimed: £500 added to your cash.") {
            $0.amount = 500
            $0.currencyCode = "GBP"
        },
        sample(.luxuryAcquired, title: "Painting", text: "£48,000") {
            var m = momentContent("Acquired", "Painting", copy: "", feel: .sealThud, sound: .stamp)
            m.centerArt = .file("luxury.a1")
            m.figureLabel = "Price"
            m.figure = .money(48_000, currencyCode: "GBP")
            m.wellLeft = "Now in your vault"
            $0.moment = m
        },
        sample(.seasonClaimed, title: "", text: "Season reward claimed.") { _ in },
        sample(.boxOpened, title: "Rare box", text: "Box opened.") {
            $0.moment = momentContent("Opened", "Rare box", copy: "Three rewards inside.", feel: .holdClimb, sound: .boxBuild)
        }
    ]
}
