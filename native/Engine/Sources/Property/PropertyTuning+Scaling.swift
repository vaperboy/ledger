extension PropertyTuning {
    public func scaled(by factor: Double) -> PropertyTuning {
        var next = self
        next.materialPrices = materialPrices.mapValues { $0 * factor }
        next.crewWeeklyWage = crewWeeklyWage * factor
        next.plot.basePricePerM2 = plot.basePricePerM2 * factor
        next.insurance.deductibleMinimum = insurance.deductibleMinimum * factor
        next.kinds = kinds.mapValues { spec in
            var scaledSpec = spec
            scaledSpec.permit.fee = spec.permit.fee * factor
            scaledSpec.upkeepPerFloorWeekly = spec.upkeepPerFloorWeekly * factor
            scaledSpec.fairRentPerUnitMonthly = spec.fairRentPerUnitMonthly * factor
            return scaledSpec
        }
        return next
    }
}
