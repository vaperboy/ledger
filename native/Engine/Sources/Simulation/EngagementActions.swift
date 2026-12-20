import Foundation
import GameCore
import Businesses

public extension GameEngine {

    var competitorsOpen: Bool { Unlocks.isOpen(state, "rivals") }

    func competitorCompanyNames() -> [String] {
        var seen = Set<String>()
        var out: [String] = []
        for co in state.companies where co.status == .open && co.type != "club" {
            guard seen.insert(Competitors.key(co)).inserted else { continue }
            out += Competitors.members(state, for: co).filter { !$0.cheapEntrant }.map { $0.companyName }
        }
        return out
    }

    var weeklyPlanOpen: Bool { Unlocks.isOpen(state, "focus") }
    var weeklyPlan: WeeklyFocus.Summary { WeeklyFocus.summary(state) }
    var weeklyPlanResults: [WeeklyFocus.Result] { WeeklyFocus.results(state) }

    var deskOpen: Bool { DeskStories.isOpen(state) }
    func deskWaiting(realDay: Int) -> Bool { DeskStories.waiting(state, realDay: realDay) }
    func deskToday(realDay: Int) -> DeskStories.Today? { DeskStories.today(state, realDay: realDay) }
    @discardableResult
    mutating func deskOpenToday(realDay: Int) -> DeskStories.Today? {
        var t: DeskStories.Today?
        update { s, d, _ in t = DeskStories.open(&s, realDay: realDay, data: d) }
        return t
    }
    @discardableResult
    mutating func deskChoose(option: Int, realDay: Int) -> DeskStories.Choice? {
        var c: DeskStories.Choice?
        update { s, d, _ in c = DeskStories.choose(&s, option: option, realDay: realDay, data: d) }
        return c
    }
    func deskPages() -> [DeskStories.ChapterPage] { DeskStories.pages(state) }
    func deskCovers() -> [String] { DeskStories.covers(state) }
    var deskDaysPlayed: Int { DeskStories.daysPlayed(state) }
    var deskPlayingOut: [String] { DeskStories.playingOut(state) }
}
