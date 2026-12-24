import SwiftUI
import GameCore
import Businesses
import Simulation

struct LevelLadderView: View {
    var engine: GameEngine

    var body: some View {
        let info: PlayerLevel.Info = engine.playerLevel
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: MB.Space.m) {
                    header(info)
                    next(info)
                    nextOutfit(info)
                    LazyVStack(spacing: MB.Space.s) {
                        ForEach(1...PlayerLevel.maxLevel, id: \.self) { (level: Int) in row(level, info).id(level) }
                    }
                    MBInfoLine("Top level is \(PlayerLevel.maxLevel). XP comes from play, goals and the first steps.", title: "Levels and XP",
                             full: "You earn \(DayLoop.dayXP) XP for each day you play, \(PlayerLevel.weekXP) for each new game week, \(PlayMissions.rewardXP(.day, .easy)) to \(PlayMissions.rewardXP(.day, .hard)) for a daily goal, \(PlayMissions.rewardXP(.week, .easy)) to \(PlayMissions.rewardXP(.week, .hard)) for a weekly goal and \(PlayerLevel.ladderXP) for each first step. All of it counts toward your level. The season pass counts goal XP in full and play XP up to \(PlayerLevel.passPlayXPPerDay) a day. Level outfits belong to your account and cannot be traded.")
                }
                .padding(.bottom, MB.Space.l)
            }
            .scrollIndicators(.hidden)
            .onAppear {
                DispatchQueue.main.async { proxy.scrollTo(max(1, info.level - 1), anchor: .top) }
            }
        }
        .accessibilityIdentifier("level-ladder")
    }

    private func header(_ info: PlayerLevel.Info) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            HStack(alignment: .firstTextBaseline) {
                Text("Level \(info.level)").mbText(.screenTitle)
                Spacer(minLength: MB.Space.s)
                Text("\(info.xp.formatted()) XP").mbText(.rowFigure, color: MB.inkSoft)
            }
            MBProgressBar(fraction: info.progress, tint: MB.brass, height: 4)
            if info.level >= PlayerLevel.maxLevel {
                Text("You reached the highest level.").mbText(.caption)
            } else {
                Text("\(info.xpIntoLevel.formatted()) of \(info.xpForNext.formatted()) XP to level \(info.level + 1)").mbText(.smallFigure, color: MB.inkSoft)
            }
        }
        .padding(.horizontal, MB.Space.xs)
    }

    @ViewBuilder private func next(_ info: PlayerLevel.Info) -> some View {
        if !Gates.ladderOn(engine.state) {
            note("Everything on this ladder is already open in this save.")
        } else if let f = LevelGates.nextLocked(engine.state) {
            let p: LevelGates.Progress = LevelGates.progress(f, engine.state)
            let names: String = LevelGates.opensWith(f).map { (x: LevelFeature) -> String in LevelGates.title(x) }.joined(separator: ", ")
            VStack(alignment: .leading, spacing: MB.Space.s) {
                Text("Next unlock").mbText(.caption, color: MB.brass)
                Text("Level \(LevelGates.level(f)): \(names)").mbText(.name).fixedSize(horizontal: false, vertical: true)
                MBProgressBar(fraction: p.fraction, tint: MB.brass, height: 4)
                Text("\(p.xpToGo.formatted()) XP to go").mbText(.smallFigure, color: MB.inkSoft)
            }
            .padding(MB.Space.m)
            .frame(maxWidth: .infinity, alignment: .leading)
            .mbGlass(RoundedRectangle(cornerRadius: MB.Radius.control, style: .continuous), tint: MB.chromeTop)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("level-next-unlock")
        } else {
            note("Every unlock on the ladder is open.")
        }
    }

    @ViewBuilder private func nextOutfit(_ info: PlayerLevel.Info) -> some View {
        if let r = LevelRewards.all.first(where: { (x: LevelRewards.Reward) -> Bool in x.level > info.level && x.outfit != nil }), let id = r.outfit, let outfit = GoldCosmetics.cosmetic(id) {
            HStack(spacing: MB.Space.m) {
                RewardThumb(item: Unlockable(outfit), size: 48)
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text("Next outfit").mbText(.caption, color: MB.brass)
                    Text("Level \(r.level): " + outfit.item.title).mbText(.bodyStrong)
                }
                Spacer(minLength: 0)
            }
            .padding(MB.Space.m)
            .frame(maxWidth: .infinity, alignment: .leading)
            .mbGlass(RoundedRectangle(cornerRadius: MB.Radius.control, style: .continuous))
            .accessibilityElement(children: .contain)
        }
    }

    private func note(_ text: String) -> some View {
        Text(text).mbText(.body, color: MB.inkSoft)
            .padding(MB.Space.m)
            .frame(maxWidth: .infinity, alignment: .leading)
            .mbGlass(RoundedRectangle(cornerRadius: MB.Radius.control, style: .continuous))
    }

    private func row(_ level: Int, _ info: PlayerLevel.Info) -> some View {
        let reached: Bool = info.level >= level
        let current: Bool = info.level == level
        let unlocks: [LevelGates.Entry] = LevelGates.unlocks(atLevel: level)
        let reward: LevelRewards.Reward? = LevelRewards.reward(at: level)
        let outfit: GoldCosmetic? = reward?.outfit.flatMap { (id: String) -> GoldCosmetic? in GoldCosmetics.cosmetic(id) }
        let rank: PlayerRanks.Rank? = PlayerRanks.reached(atLevel: level)
        let skins: [GoldCosmetic] = LevelRewards.skins(at: level)
        let cards: [CardDef] = LevelRewards.cards(at: level)
        let notable: Bool = !unlocks.isEmpty || outfit != nil || rank != nil || !skins.isEmpty || !cards.isEmpty
        return HStack(alignment: .top, spacing: MB.Space.m) {
            Text("\(level)").mbText(.rowFigure, color: reached ? MB.ink : MB.inkSoft)
                .frame(width: 34, alignment: .leading)
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                if let rank {
                    Text("Rank: " + rank.title).mbText(.bodyStrong, color: reached ? MB.brass : MB.inkSoft)
                }
                ForEach(unlocks) { (u: LevelGates.Entry) in
                    HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
                        MBGlyphView(glyph: reached ? MBGlyph.check : MBGlyph.lock, size: 12, tint: reached ? MB.gain : MB.inkFaint)
                        VStack(alignment: .leading, spacing: MB.Space.xxs) {
                            Text(u.title).mbText(.bodyStrong, color: reached ? MB.ink : MB.inkSoft)
                            Text(u.gives.prefix(1).uppercased() + u.gives.dropFirst()).mbText(.caption).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                if let outfit { RewardChip(item: Unlockable(outfit), text: outfit.item.title + " outfit", size: 34) }
                ForEach(skins) { (c: GoldCosmetic) in RewardChip(item: Unlockable(c), text: LevelRewards.skinName(c), size: 34) }
                ForEach(cards) { (d: CardDef) in RewardChip(item: .card(d), text: d.name + " card", size: 34) }
                if let reward {
                    RewardChip(item: .gold(reward.gold), text: "+\(reward.gold) gold", size: 26, dimmed: reached)
                } else if level == 1 {
                    Text("Where every game starts.").mbText(.caption)
                }
            }
            Spacer(minLength: 0)
            if current { MBStatusPill(text: "You are here", state: .live) }
        }
        .padding(notable || current ? MB.Space.m : MB.Space.s)
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbGlass(RoundedRectangle(cornerRadius: MB.Radius.control, style: .continuous), tint: current ? MB.chromeTop : nil)
        .overlay(RoundedRectangle(cornerRadius: MB.Radius.control, style: .continuous).strokeBorder(MBInk(current ? MB.brass : Color.clear), lineWidth: 1.5))
        .opacity(reached && !current ? 0.75 : 1)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("level-rung-\(level)")
    }
}

extension View {
    func levelLadderPopup(isPresented: Binding<Bool>, engine: GameEngine) -> some View {
        mbSheet(isPresented: isPresented, title: "Level map", detent: .page) { LevelLadderView(engine: engine) }
    }
}
