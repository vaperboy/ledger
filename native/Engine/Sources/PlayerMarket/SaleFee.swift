public enum SaleFee {
    public static let rate = 0.03

    public static func onSale(of price: Double) -> Double {
        CentRounding.cents(price * rate)
    }
}
