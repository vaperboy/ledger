import Foundation
import GameCore

enum CircleBuying {
    static func apply(_ s: inout GameState, _ i: Int, _ bd: Trade, _ ctx: inout CompanyWeek.WeekContext, data: GameData) {
        let co = s.companies[i]
        guard let plan = GoodsFlow.plan(co), plan.share > 0, ctx.cogs > 0 else { return }
        let value = ctx.cogs * plan.share
        let w = World(state: s, data: data)
        let used = GoodsFlow.consume(&s, companyIndex: i, valueNeeded: value, availability: 1, w)
        s.companies[i].inventory = max(0, s.companies[i].inventory - used.stock)
        ctx.cogs += used.total - value
        ctx.goodsCost = used.stock
        ctx.goodsHandled = true
    }
}
