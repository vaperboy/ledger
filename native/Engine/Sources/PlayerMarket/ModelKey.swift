import GameCore

public enum ModelKey {
    public static func equipment(trade: String, equipmentID: String) -> String { "eq.\(trade).\(equipmentID)" }

    public static func vehicle(modelID: String) -> String { "veh.\(modelID)" }

    public static func subject(trade: String, equipmentID: String) -> ReferenceSubject { .model(equipment(trade: trade, equipmentID: equipmentID)) }

    public static func subject(vehicleModelID: String) -> ReferenceSubject { .model(vehicle(modelID: vehicleModelID)) }
}
