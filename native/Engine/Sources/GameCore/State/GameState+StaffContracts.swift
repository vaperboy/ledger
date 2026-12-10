import Foundation

extension GameState {
    private func contracts(ofBusiness businessID: Int?) -> [HoldingRecord] {
        guard let businessID else { return holdings.records.filter { $0.ref.kind == .employmentContract && $0.owner == playerOwner && $0.usedBy == nil && !member($0).isBuilder } }
        return holdings.used(by: businessID, kind: .employmentContract).filter { $0.owner == playerOwner }
    }

    func staffContractRecords(ofBusiness businessID: Int) -> [HoldingRecord] { contracts(ofBusiness: businessID) }

    public func staff(ofBusiness businessID: Int, atBuilding building: AssetRef) -> [StaffMember] {
        staff(ofBusiness: businessID).filter { $0.locationBuildingID == building.id }
    }

    public func staffWithoutLocation(ofBusiness businessID: Int) -> [StaffMember] {
        staff(ofBusiness: businessID).filter { $0.locationBuildingID == nil }
    }

    public mutating func assignStaff(personID: Int, toBuilding building: AssetRef?) {
        let ref = AssetRef(kind: .employmentContract, id: personID)
        guard let r = holdings.record(ref), let businessID = r.usedBy else { return }
        if let building, holdings.record(building)?.usedBy != businessID { return }
        var m = member(r)
        m.locationBuildingID = building?.id
        writeContract(m, businessID: businessID)
    }

    private func member(_ record: HoldingRecord) -> StaffMember { StaffMember(raw: record.detail) }

    public func staff(ofBusiness businessID: Int) -> [StaffMember] {
        contracts(ofBusiness: businessID).map(member).filter { !$0.isManager }
    }

    public func staff(of company: Company) -> [StaffMember] { staff(ofBusiness: company.id) }

    public func payrollMembers(ofBusiness businessID: Int) -> [StaffMember] { contracts(ofBusiness: businessID).map(member) }
    public func payrollMembers(of company: Company) -> [StaffMember] { payrollMembers(ofBusiness: company.id) }

    public func managerContract(ofBusiness businessID: Int) -> StaffMember? {
        contracts(ofBusiness: businessID).map(member).first { $0.isManager }
    }

    public func headOfficeStaff() -> [StaffMember] { contracts(ofBusiness: nil).map(member) }

    public func hasHeadOffice(_ role: String) -> Bool { headOfficeStaff().contains { $0.role == role } }

    public mutating func hireHeadOfficeStaff(personID: Int, role: String, name: String, monthlyWage: Double, tag: String? = nil) {
        var m = StaffMember(raw: ["name": .string(name)])
        m.id = personID
        m.role = role
        m.monthlyWage = monthlyWage
        m.hiredWeek = week
        if let tag { m.set("by", tag) }
        writeContract(m, businessID: nil)
    }

    public mutating func updateHeadOfficeStaff(personID: Int, _ change: (inout JSONValue) -> Void) {
        let ref = AssetRef(kind: .employmentContract, id: personID)
        guard let r = holdings.record(ref), r.usedBy == nil else { return }
        var v = JSONValue.object(r.detail)
        change(&v)
        try? holdings.setDetail(ref, v.object)
    }

    public var allStaffContracts: [StaffMember] {
        holdings.records.filter { $0.ref.kind == .employmentContract && $0.owner == playerOwner }.map(member)
    }

    public func contractBusiness(ofPerson personID: Int) -> Int? {
        holdings.record(AssetRef(kind: .employmentContract, id: personID))?.usedBy
    }

    public subscript(staffAt companyIndex: Int) -> [StaffMember] {
        get { staff(ofBusiness: companies[companyIndex].id) }
        set { replaceStaff(newValue, ofBusiness: companies[companyIndex].id) }
    }

    public mutating func replaceStaff(_ list: [StaffMember], ofBusiness businessID: Int) {
        let keep = Set(list.map { $0.id })
        for r in contracts(ofBusiness: businessID) where !member(r).isManager && !keep.contains(r.ref.id) { try? holdings.remove(r.ref) }
        for m in list { writeContract(m, businessID: businessID) }
    }

    public mutating func hireStaff(_ m: StaffMember, intoBusiness businessID: Int?) {
        writeContract(m, businessID: businessID)
    }

    private mutating func writeContract(_ m: StaffMember, businessID: Int?) {
        let ref = AssetRef(kind: .employmentContract, id: m.id)
        if let existing = holdings.record(ref) {
            if existing.detail != m.raw { try? holdings.setDetail(ref, m.raw) }
            if existing.usedBy != businessID { if let businessID { try? holdings.assign(ref, toBusiness: businessID) } else { try? holdings.unassign(ref) } }
        } else {
            try? holdings.add(HoldingRecord(ref: ref, owner: playerOwner, usedBy: businessID, detail: m.raw))
        }
    }

    public func managerWage(ofBusiness businessID: Int) -> Double { managerContract(ofBusiness: businessID)?.monthlyWage ?? 0 }
    public func managerProfitShare(ofBusiness businessID: Int) -> Double { managerContract(ofBusiness: businessID)?.profitShare ?? 0 }

    public mutating func appointManager(personID: Int, ofBusiness businessID: Int, monthlyWage: Double, profitShare: Double = 0) {
        clearManager(ofBusiness: businessID)
        var m = StaffMember(raw: [:])
        m.id = personID
        m.role = StaffMember.managerRole
        m.monthlyWage = monthlyWage
        m.profitShare = profitShare
        m.hiredWeek = week
        if let ci = companyIndex(businessID) { companies[ci].managerID = personID }
        writeContract(m, businessID: businessID)
    }

    public mutating func clearManager(ofBusiness businessID: Int) {
        if let contract = managerContract(ofBusiness: businessID) { try? holdings.remove(AssetRef(kind: .employmentContract, id: contract.id)) }
        if let ci = companyIndex(businessID) { companies[ci].managerID = nil }
    }

    public mutating func setManagerWage(_ wage: Double, ofBusiness businessID: Int) { updateManager(businessID) { $0.monthlyWage = wage } }
    public mutating func setManagerProfitShare(_ share: Double, ofBusiness businessID: Int) { updateManager(businessID) { $0.profitShare = share } }

    private mutating func updateManager(_ businessID: Int, _ change: (inout StaffMember) -> Void) {
        guard var m = managerContract(ofBusiness: businessID) else { return }
        change(&m)
        writeContract(m, businessID: businessID)
    }

    public mutating func endContract(ofPerson personID: Int) {
        try? holdings.remove(AssetRef(kind: .employmentContract, id: personID))
    }

    public mutating func endContracts(ofBusiness businessID: Int) {
        for r in contracts(ofBusiness: businessID) {
            if var p = people[r.ref.id] { p.employerID = 0; people[r.ref.id] = p }
            try? holdings.remove(r.ref)
        }
        if let ci = companyIndex(businessID) { companies[ci].managerID = nil }
    }

    public mutating func moveContracts(from sourceID: Int, to targetID: Int) {
        for r in contracts(ofBusiness: sourceID) where !member(r).isManager {
            if var p = people[r.ref.id] { p.employerID = targetID; people[r.ref.id] = p }
            try? holdings.assign(r.ref, toBusiness: targetID)
        }
    }

    public mutating func handContractsToBuyer(ofBusiness businessID: Int, buyer: OwnerRef) {
        for r in contracts(ofBusiness: businessID) {
            if var p = people[r.ref.id] { p.employerID = 0; people[r.ref.id] = p }
            try? holdings.transfer(r.ref, to: buyer)
        }
        if let ci = companyIndex(businessID) { companies[ci].managerID = nil }
    }

    public mutating func moveHeadOfficeStaff(toBusiness businessID: Int) {
        for r in contracts(ofBusiness: nil) { try? holdings.assign(r.ref, toBusiness: businessID) }
    }
}

extension GameState {
    public func builderCrew() -> [StaffMember] {
        holdings.records
            .filter { $0.ref.kind == .employmentContract && $0.owner == playerOwner && $0.usedBy == nil }
            .map { StaffMember(raw: $0.detail) }
            .filter(\.isBuilder)
            .sorted { $0.id < $1.id }
    }

    public func builder(personID: Int) -> StaffMember? {
        builderCrew().first { $0.id == personID }
    }

    public var builderWeeklyPay: Double {
        builderCrew().reduce(0) { $0 + $1.monthlyWage * 12 / 52 }
    }

    @discardableResult
    public mutating func hireBuilder(personID: Int, name: String, monthlyWage: Double) -> Bool {
        let ref = AssetRef(kind: .employmentContract, id: personID)
        guard !holdings.contains(ref) else { return false }
        var m = StaffMember(raw: ["name": .string(name)])
        m.id = personID
        m.role = StaffMember.builderRole
        m.monthlyWage = monthlyWage
        m.hiredWeek = week
        return (try? holdings.add(HoldingRecord(ref: ref, owner: playerOwner, usedBy: nil, detail: m.raw))) != nil
    }

    @discardableResult
    public mutating func dismissBuilder(personID: Int) -> Bool {
        guard builder(personID: personID) != nil else { return false }
        return (try? holdings.remove(AssetRef(kind: .employmentContract, id: personID))) != nil
    }
}
