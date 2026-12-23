extension ProductionCatalogue {
    public func scaled(by factor: Double) -> ProductionCatalogue {
        var next = self
        next.goods = goods.map { good in
            var scaledGood = good
            scaledGood.basePrice = good.basePrice * factor
            return scaledGood
        }
        next.machines = machines.map { machine in
            var scaledMachine = machine
            scaledMachine.purchasePrice = machine.purchasePrice * factor
            return scaledMachine
        }
        next.wagePerHour = wagePerHour * factor
        return next
    }
}
