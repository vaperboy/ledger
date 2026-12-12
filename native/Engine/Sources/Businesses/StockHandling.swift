import Foundation
import GameCore

public enum StockHandling {
    public static func level(_ co: Company) -> Int { min(2, max(0, co.int(CompanyKey.orderGenerosity, 1))) }
}
