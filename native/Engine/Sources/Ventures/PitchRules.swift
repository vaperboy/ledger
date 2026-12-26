import GameCore

public enum PitchRules {
    public static let convertPercent = 80
    public static let deadlineChoices = [4, 8, 13, 26]
    public static let leastGoal = 10_000.0
    public static let leastBacking = 100.0

    public static func start(id: Int, name: String, founder: OwnerRef, style: PitchStyle, goal: Double, deadlineWeeks: Int, week: Int, tradeID: String?, cityID: String?,
                             samplesCost: Double, marketingCost: Double, leastGoal: Double) -> Result<PitchOutcome, PitchError> {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return .failure(.emptyName) }
        guard VentureCents.cents(goal) >= VentureCents.cents(leastGoal) else { return .failure(.goalTooSmall(least: leastGoal)) }
        guard deadlineChoices.contains(deadlineWeeks) else { return .failure(.deadlineNotAllowed) }
        let samples = VentureCents.rounded(samplesCost)
        let marketing = VentureCents.rounded(marketingCost)
        let pitch = Pitch(id: id, name: trimmed, founder: founder, style: style, goal: VentureCents.rounded(goal), startedWeek: week, deadlineWeek: week + deadlineWeeks,
                          tradeID: tradeID, cityID: cityID, samplesPaid: samples, marketingPaid: marketing)
        let payments = [PitchPayment(owner: founder, amount: -samples, reason: .samples), PitchPayment(owner: founder, amount: -marketing, reason: .marketing)]
        return .success(PitchOutcome(pitch: pitch, payments: payments))
    }

    public static func back(pitch: Pitch, owner: OwnerRef, amount: Double, week: Int, leastBacking: Double) -> Result<PitchOutcome, PitchError> {
        guard pitch.status == .open else { return .failure(.notOpen) }
        guard week < pitch.deadlineWeek else { return .failure(.pastDeadline) }
        let cents = VentureCents.cents(amount)
        let room = VentureCents.cents(pitch.room)
        guard room > 0 else { return .failure(.overGoal(room: 0)) }
        guard cents >= min(VentureCents.cents(leastBacking), room) else { return .failure(.backingTooSmall(least: leastBacking)) }
        guard cents <= room else { return .failure(.overGoal(room: pitch.room)) }
        var updated = pitch
        updated.backings.append(PitchBacking(owner: owner, amount: VentureCents.amount(cents), week: week))
        return .success(PitchOutcome(pitch: updated, payments: [PitchPayment(owner: owner, amount: -VentureCents.amount(cents), reason: .backing)]))
    }

    public static func refund(pitch: Pitch, week: Int) -> Result<PitchOutcome, PitchError> {
        guard pitch.status == .open else { return .failure(.notOpen) }
        var updated = pitch
        updated.status = .refunded
        updated.endedWeek = week
        let payments = pitch.backers.map { PitchPayment(owner: $0.owner, amount: $0.amount, reason: .refund) }
        return .success(PitchOutcome(pitch: updated, payments: payments))
    }

    public static func convert(pitch: Pitch, ventureID: VentureID, homeCountry: String, week: Int, shareValue: Double) -> Result<PitchConversion, PitchError> {
        guard pitch.status == .open else { return .failure(.notOpen) }
        guard pitch.canConvert else { return .failure(.belowConvertLine) }
        let backers = pitch.backers
        let totalShares = max(1, Int(saturating: (pitch.raised / shareValue).rounded()))
        let shares = VentureCents.split(total: totalShares, weights: backers.map { VentureCents.cents($0.amount) })
        guard shares.allSatisfy({ $0 > 0 }) else { return .failure(.tooManyShares) }
        var table = VentureCapTable()
        for (backer, count) in zip(backers, shares) { table.add(count, to: backer.owner) }
        let venture = Venture(id: ventureID, name: pitch.name, homeCountry: homeCountry, cash: pitch.raised, capTable: table, foundedWeek: week, director: pitch.founder)
        var converted = pitch
        converted.status = .converted
        converted.endedWeek = week
        converted.ventureID = ventureID.rawValue
        return .success(PitchConversion(pitch: converted, venture: venture))
    }

    public static func cancel(pitch: Pitch, by owner: OwnerRef, week: Int) -> Result<PitchOutcome, PitchError> {
        guard pitch.founder == owner else { return .failure(.notFounder) }
        return refund(pitch: pitch, week: week)
    }
}
