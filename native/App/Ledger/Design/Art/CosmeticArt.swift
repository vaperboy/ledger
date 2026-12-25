import SwiftUI
import Simulation
#if canImport(UIKit)
import UIKit
#endif

enum CosmeticArt {
    private final class Book: @unchecked Sendable {
        let lock = NSLock()
        var stems: [String: String] = [:]
        var tall: [String: String] = [:]
    }
    private static let book = Book()
    private static let none = ""

    static func candidates(_ category: ArtCategory, id: String, art: String) -> [String] {
        var out: [String] = [category.rawValue + "." + id]
        if !art.isEmpty {
            out.append(art)
            out.append(category.rawValue + "." + art)
            if category == .backdrop || art.hasPrefix("gold.backdrop.") { out.append("backdrop." + art) }
        }
        return out
    }

    #if canImport(UIKit)
    static func stem(_ category: ArtCategory, _ id: String) -> String? {
        let key: String = category.rawValue + "|" + id
        book.lock.lock()
        if let hit = book.stems[key] { book.lock.unlock(); return hit.isEmpty ? nil : hit }
        book.lock.unlock()
        let item: SeasonReward? = SeasonRewards.item(id)
        let names: [String] = candidates(category, id: id, art: item?.art ?? "")
        let preferred: [String] = item?.kind == .screenBackground ? names.map { $0 + ".tall" } : []
        let found: String = (preferred + names).first { ArtIndex.has($0) } ?? none
        book.lock.lock()
        book.stems[key] = found
        book.lock.unlock()
        return found.isEmpty ? nil : found
    }

    static func source(_ r: SeasonReward) -> ArtSource? {
        ArtLibrary.catalogueSource(ItemArt.category(of: r), r.id)
    }

    static func tallSource(_ r: SeasonReward) -> ArtSource? {
        tallStem(r).flatMap { ArtIndex.url($0) }.map { ArtSource.file($0) }
    }

    static func tallStem(_ r: SeasonReward) -> String? {
        let key: String = r.id
        book.lock.lock()
        if let hit = book.tall[key] { book.lock.unlock(); return hit.isEmpty ? nil : hit }
        book.lock.unlock()
        let found: String = candidates(.backdrop, id: r.id, art: r.art).map { $0 + ".tall" }.first { ArtIndex.has($0) } ?? none
        book.lock.lock()
        book.tall[key] = found
        book.lock.unlock()
        return found.isEmpty ? nil : found
    }

    static func has(_ r: SeasonReward) -> Bool { source(r) != nil }
    #else
    static func has(_ r: SeasonReward) -> Bool { false }
    #endif
}

extension SeasonReward {
    var isWearable: Bool { kind == .outfit || kind == .hair || kind == .face || kind == .skin }
    var effectLine: String {
        switch kind {
        case .backdrop: return fitsPlayerCard ? "Behind your player card, your Home and your profile" : "Behind one of your companies"
        case .screenBackground: return "Behind Home and your game pages. Phone apps keep their own look."
        case .richListFlair: return "Next to your name on your card and in rankings"
        case .outfit: return "Your character wears it everywhere"
        case .hair, .face, .skin: return "Changes your character everywhere"
        case .bankCard: return "The picture on your money card on Home"
        case .tradePlate: return "Under your company name"
        case .buildingStyle: return "A roof for one of your company buildings"
        default: return kindLabel
        }
    }
}
