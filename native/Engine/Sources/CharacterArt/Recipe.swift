import Foundation

public enum CharacterMood: String, CaseIterable, Hashable, Sendable { case calm, smile, proud, worried }

public struct CharacterRecipe: Hashable, Sendable {
    public var person: String
    public var mood: CharacterMood
    public var outfit: String?
    public var hair: String?
    public var hairColour: String
    public var beard: Bool
    public var glasses: String?
    public var hat: String?
    public var mask: String?
    public var scarf: String?
    public var neck: String?

    public init(person: String, mood: CharacterMood = .calm, outfit: String? = nil, hair: String? = nil, hairColour: String = "black", beard: Bool = false,
                glasses: String? = nil, hat: String? = nil, mask: String? = nil, scarf: String? = nil, neck: String? = nil) {
        self.person = person; self.mood = mood; self.outfit = outfit; self.hair = hair; self.hairColour = hairColour; self.beard = beard
        self.glasses = glasses; self.hat = hat; self.mask = mask; self.scarf = scarf; self.neck = neck
    }

    public var face: String { person + "." + mood.rawValue }

    public func slots(_ manifest: CharacterManifest) -> [String] {
        var order = CharacterRules.stackOrder
        if scarf != nil, let hair, CharacterRules.behindScarf.contains(hair) {
            order.removeAll { $0 == "scarf" }
            order.insert("scarf", at: (order.firstIndex(of: "hair") ?? order.count - 1) + 1)
        }
        if let mask, manifest.has(mask + ".over") {
            order.insert("mask.over", at: (order.firstIndex(of: "hair") ?? order.count - 1) + 1)
        }
        return order
    }

    public func layers(_ manifest: CharacterManifest) -> [String] {
        var out: [String] = [face, face + ".brows"]
        let cut = manifest.entries[face]?.cut ?? "m"
        if let outfit, let worn = manifest.outfitLayer(outfit, cut: cut) { out += [worn, worn + ".back", worn + ".bodymask", worn + ".inner"] }
        if let hair { out += [hair, hair + ".back", hair + ".shade"] }
        for item in [glasses, hat, mask, scarf, neck].compactMap({ $0 }) { out += [item, item + ".back", item + ".over", item + ".lens", item + ".arm"] }
        return out.filter { manifest.has($0) }
    }
}
