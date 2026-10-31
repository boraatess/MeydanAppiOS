import Foundation

struct FollowUser: Identifiable, Codable {
    let id: String
    let name: String
    let username: String
    let profileImageURL: String?
    var isFavorite: Bool
}

struct UserNetworkResponse: Decodable, Sendable {
    let followers: [FavoriteStreamerResponse]
    let following: [FavoriteStreamerResponse]

    init(followers: [FavoriteStreamerResponse], following: [FavoriteStreamerResponse]) {
        self.followers = followers
        self.following = following
    }

    private enum CodingKeys: String, CodingKey {
        case followers
        case following
        case results
        case data
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)

        if let results = try? container.decode(UserNetworkPayload.self, forKey: .results) {
            followers = results.followers
            following = results.following
        } else if let data = try? container.decode(UserNetworkPayload.self, forKey: .data) {
            followers = data.followers
            following = data.following
        } else {
            followers = (try? container.decode([FavoriteStreamerResponse].self, forKey: .followers)) ?? []
            following = (try? container.decode([FavoriteStreamerResponse].self, forKey: .following)) ?? []
        }
    }
}

private struct UserNetworkPayload: Decodable, Sendable {
    let followers: [FavoriteStreamerResponse]
    let following: [FavoriteStreamerResponse]

    private enum CodingKeys: String, CodingKey {
        case followers
        case following
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        followers = (try? container.decode([FavoriteStreamerResponse].self, forKey: .followers)) ?? []
        following = (try? container.decode([FavoriteStreamerResponse].self, forKey: .following)) ?? []
    }
}

struct NetworkPageResponse: Decodable, Sendable {
    let users: [FavoriteStreamerResponse]
    private enum CodingKeys: String, CodingKey { case data, users, followers, following, results }
    init(from decoder: Decoder) throws {
        if let users = try? decoder.singleValueContainer().decode([FavoriteStreamerResponse].self) {
            self.users = users
            return
        }
        let container = try decoder.container(keyedBy: CodingKeys.self)
        for key in [CodingKeys.users, .followers, .following, .results, .data] {
            if let users = try? container.decode([FavoriteStreamerResponse].self, forKey: key) {
                self.users = users
                return
            }
        }
        if let nested = try? container.decode(NetworkPageResponse.self, forKey: .data) {
            self.users = nested.users
            return
        }
        throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Network user list missing"))
    }
}
