public enum PropertyLoanRule {
    public static func canSecureLoan(_ building: Building) -> Bool { building.insured }

    public static func mustStayInsured(securingLoan: Bool) -> Bool { securingLoan }

    public static func setInsured(_ building: Building, to insured: Bool, securingLoan: Bool) -> Building? {
        guard insured || !mustStayInsured(securingLoan: securingLoan) else { return nil }
        var next = building
        next.insured = insured
        return next
    }
}
