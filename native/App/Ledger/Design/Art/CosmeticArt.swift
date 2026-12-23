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

    static func sampleCrop(itemID: String) -> Alignment {
        SeasonRewards.item(itemID)?.art.hasPrefix("ground.") == true ? .top : .center
    }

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
        let art: String = SeasonRewards.item(id)?.art ?? ""
        let found: String = candidates(category, id: id, art: art).first { ArtIndex.has($0) } ?? none
        book.lock.lock()
        book.stems[key] = found
        book.lock.unlock()
        return found.isEmpty ? nil : found
    }

    static func source(_ r: SeasonReward) -> ArtSource? {
        ArtLibrary.catalogueSource(ItemArt.category(of: r), r.id)
    }

    static func tallSource(_ r: SeasonReward) -> ArtSource? {
        let key: String = r.id
        book.lock.lock()
        if let hit = book.tall[key] { book.lock.unlock(); return hit.isEmpty ? nil : ArtIndex.url(hit).map { ArtSource.file($0) } }
        book.lock.unlock()
        let found: String = candidates(.backdrop, id: r.id, art: r.art).map { $0 + ".tall" }.first { ArtIndex.has($0) } ?? none
        book.lock.lock()
        book.tall[key] = found
        book.lock.unlock()
        return found.isEmpty ? nil : ArtIndex.url(found).map { ArtSource.file($0) }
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
        case .screenBackground: return "Behind every screen of the game"
        case .richListFlair: return "Next to your name on your card and in rankings"
        case .outfit: return "Your character wears it everywhere"
        case .hair, .face, .skin: return "Changes your character everywhere"
        case .bankCard: return "Your net-worth card on Home"
        case .tradePlate: return "Under your company name"
        default: return kindLabel
        }
    }
}
