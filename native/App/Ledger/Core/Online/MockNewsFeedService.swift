import Foundation
import Businesses

final class MockNewsFeedService: NewsFeedService {
    func isFriend(_ playerID: String) -> Bool { OnlineDirectoryCache.players.first { $0.id == playerID }?.relation == .friend }

    func events(now: Date) async -> [PlayerEvent] { [] }
}
