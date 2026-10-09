//
//  OtherUser.swift
//  Meydan-IOS
//
//  Created by bora ateş on 24.04.2026.
//

import Foundation
// MARK: - /user/me Response Models
struct OtherUserResponse: Decodable, Sendable {
    let status: String?
    let user: MeUser
    let isFollowing: Bool?
    let isFavorite: Bool?
    let isBlocked: Bool?
    let shareUrl: String?
    let isMe: Bool?
    let isFollower: Bool?

    private enum CodingKeys: String, CodingKey {
        case status, user, data, isFollowing, isFavorite, isBlocked, shareUrl
        case is_me, is_following, is_follower, is_blocked, is_favorited
    }
    init(from decoder: Decoder) throws {
        let root = try decoder.container(keyedBy: CodingKeys.self)
        status = try root.decodeIfPresent(String.self, forKey: .status)
        let payload = root.contains(.data)
            ? try root.nestedContainer(keyedBy: CodingKeys.self, forKey: .data) : root
        user = try payload.decode(MeUser.self, forKey: .user)
        let flags = try payload.nestedContainer(keyedBy: CodingKeys.self, forKey: .user)
        isFollowing = try flags.decodeIfPresent(Bool.self, forKey: .is_following)
            ?? root.decodeIfPresent(Bool.self, forKey: .isFollowing)
        isFavorite = try flags.decodeIfPresent(Bool.self, forKey: .is_favorited)
            ?? root.decodeIfPresent(Bool.self, forKey: .isFavorite)
        isBlocked = try flags.decodeIfPresent(Bool.self, forKey: .is_blocked)
            ?? root.decodeIfPresent(Bool.self, forKey: .isBlocked)
        isMe = try flags.decodeIfPresent(Bool.self, forKey: .is_me)
        isFollower = try flags.decodeIfPresent(Bool.self, forKey: .is_follower)
        shareUrl = try payload.decodeIfPresent(String.self, forKey: .shareUrl)
            ?? root.decodeIfPresent(String.self, forKey: .shareUrl)
    }
}

struct OtherUser: Decodable, Sendable {
    let id: String?
    let _id: String?
    let fullName: String?
    let username: String?
    let email: String?
    let authProvider: String?
    let status: Int?
    let confirmed: Bool?
    let role: Int?
    let visible: Int?
    let profile: MeUserProfile?
    let createdAt: String?
    let updatedAt: String?

    enum CodingKeys: String, CodingKey {
        case id = "id"
        case _id = "_id"
        case fullName, username, email, authProvider, status, confirmed, role, visible, profile, createdAt, updatedAt
    }
}

struct OtherUserProfile: Decodable, Sendable {
    let bio: String?
    let avatar: String?
    let followers: [UserRelationshipReference]?
    let following: [UserRelationshipReference]?
    let hobbies: [String]?
    let birthDate: String?

    enum CodingKeys: String, CodingKey {
        case bio, avatar, followers, following, hobbies
        case birthDate = "birthday"
    }
}
