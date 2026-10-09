//
//  BlockedUser.swift
//  Meydan-IOS
//
//  Created by bora ateş on 24.04.2026.
//

import Foundation

struct BlockedUser: Decodable, Identifiable, Equatable, Sendable {
    let id: String
    let fullName: String
    let username: String?
    let profile: ProfileResponse?
    
    var avatar: String? {
        profile?.avatar
    }
    
    enum CodingKeys: String, CodingKey {
        case id = "_id"
        case fullName = "fullName"
        case username = "username"
        case profile = "profile"
    }
}

struct BlockedUsersResponse: Decodable, Sendable {
    let status: String?
    let blockedUsers: [BlockedUser]
    init(status: String?, blockedUsers: [BlockedUser]) {
        self.status = status
        self.blockedUsers = blockedUsers
    }
    private enum CodingKeys: String, CodingKey { case status, data, blockedUsers, blocked_users }
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        status = try container.decodeIfPresent(String.self, forKey: .status)
        if container.contains(.data) {
            let data = try container.nestedContainer(keyedBy: CodingKeys.self, forKey: .data)
            blockedUsers = try data.decode([BlockedUser].self, forKey: .blocked_users)
        } else {
            blockedUsers = try container.decode([BlockedUser].self, forKey: .blockedUsers)
        }
    }
}
