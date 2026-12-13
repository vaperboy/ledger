public enum MachineLeaseDetail {
    public static let monthly = "leaseMonthly"
    public static let endWeek = "leaseEndWeek"
    public static let price = "leasePrice"
    public static let name = "leaseName"
}

extension HoldingRecord {
    public var isLeased: Bool { detail[MachineLeaseDetail.monthly] != nil }
    public var leaseMonthly: Double { (detail[MachineLeaseDetail.monthly]?.double ?? 0).finiteOrZero }
    public var leaseEndWeek: Int { detail[MachineLeaseDetail.endWeek]?.int ?? 0 }
    public var leasePrice: Double { (detail[MachineLeaseDetail.price]?.double ?? 0).finiteOrZero }
    public var leaseName: String { detail[MachineLeaseDetail.name]?.string ?? "machine" }
}
