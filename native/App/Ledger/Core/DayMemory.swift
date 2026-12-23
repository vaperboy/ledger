import SwiftUI

@propertyWrapper
struct DayKept<Value: RawRepresentable>: DynamicProperty where Value.RawValue == String {
    @Environment(GameStore.self) private var store
    private let key: String
    private let first: Value

    init(wrappedValue: Value, _ key: String) {
        self.first = wrappedValue
        self.key = key
    }

    @MainActor var wrappedValue: Value {
        get { store.dayMemory[key].flatMap { (raw: String) -> Value? in Value(rawValue: raw) } ?? first }
        nonmutating set { store.dayMemory[key] = newValue.rawValue }
    }

    @MainActor var projectedValue: Binding<Value> {
        let kept: DayKept<Value> = self
        return Binding(get: { kept.wrappedValue }, set: { (v: Value) in kept.wrappedValue = v })
    }
}
