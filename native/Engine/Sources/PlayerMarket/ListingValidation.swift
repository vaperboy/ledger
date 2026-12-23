import GameCore

enum ListingValidation {
    static func problem(in request: ListingRequest) -> ListingProblem? {
        if request.unitPrice <= 0 { return .nonPositivePrice }
        if request.quantity <= 0 { return .nonPositiveQuantity }
        switch request.kind {
        case .goods:
            if request.good == nil { return .missingGood }
            if !request.assets.isEmpty || request.bundle != nil { return .wrongAssets }
        case .equipmentOrVehicle:
            let allowed = request.assets.allSatisfy { $0.kind == .equipment || $0.kind == .vehicle }
            if request.good == nil { return .missingGood }
            if request.assets.isEmpty || !allowed || request.quantity != 1 || request.bundle != nil { return .wrongAssets }
        case .buildingForSale, .buildingForRent:
            if request.assets.count != 1 || request.assets[0].kind != .building || request.quantity != 1 { return .wrongAssets }
            if request.kind == .buildingForRent && (request.leaseTermMonths ?? 0) <= 0 { return .missingLeaseTerm }
        case .plot, .plotForRent:
            if request.assets.count != 1 || request.assets[0].kind != .plot || request.quantity != 1 { return .wrongAssets }
            if request.kind == .plotForRent && (request.leaseTermMonths ?? 0) <= 0 { return .missingLeaseTerm }
        case .wholeBusiness:
            guard let bundle = request.bundle else { return .missingBundle }
            if bundle.movingAssets.isEmpty || request.quantity != 1 { return .wrongAssets }
        case .businessShare:
            guard let share = request.bundle?.share, request.bundle?.movingAssets.isEmpty == true, request.assets.isEmpty, request.quantity == 1 else { return .wrongAssets }
            if !(1...99).contains(share.percent) { return .wrongAssets }
        }
        return nil
    }
}
