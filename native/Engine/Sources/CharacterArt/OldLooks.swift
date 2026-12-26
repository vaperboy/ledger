import Foundation

public extension CharacterManifest {
    static let fallbackPerson = "person.erik"
    static let fallbackOutfit = "outfit.shirt"

    func person(face: Int) -> String { faces?["face.\(face)"] ?? Self.fallbackPerson }

    func drawnOutfit(_ id: String) -> (key: String, standsIn: Bool) {
        if isDrawn(id) { return (id, false) }
        if let other = stand_in?[id], isDrawn(other) { return (other, true) }
        return (Self.fallbackOutfit, true)
    }

    func isDrawn(_ outfit: String) -> Bool { outfits[outfit].map { !$0.isEmpty && $0.values.allSatisfy(has) } ?? false }

    func hairLayer(_ id: String) -> String? {
        guard let entry = hair["hair." + id] else { return nil }
        return entry.flatMap { has($0) ? $0 : nil }
    }

    static func hairColour(_ index: Int) -> String {
        let names = CharacterRules.hairColourNames
        return names[max(0, min(names.count - 1, index))]
    }
}
