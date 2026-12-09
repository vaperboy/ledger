public enum CentRounding {
    public static func cents(_ amount: Double) -> Double {
        (amount * 100).rounded() / 100
    }
}
