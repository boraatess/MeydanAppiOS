import Foundation

/// Local successful mutations take precedence over in-flight or stale server snapshots.
struct BlockedUsersFilter: Equatable {
    private var serverUsers: [String: String] = [:]
    private var overrides: [String: Bool] = [:]
    private var knownUsernames: [String: String] = [:]

    mutating func replaceServerUsers(_ users: [(String, String)]) {
        serverUsers = [:]
        for (id, username) in users where !id.isEmpty {
            serverUsers[id] = Self.normalize(username)
            knownUsernames[id] = Self.normalize(username)
        }
    }

    mutating func setBlocked(_ blocked: Bool, userId: String, username: String? = nil) {
        guard !userId.isEmpty else { return }
        overrides[userId] = blocked
        if let username, !username.isEmpty { knownUsernames[userId] = Self.normalize(username) }
    }

    func contains(userId: String?, username: String? = nil) -> Bool {
        if let id = userId?.trimmingCharacters(in: .whitespacesAndNewlines), !id.isEmpty {
            return overrides[id] ?? (serverUsers[id] != nil)
        }
        let name = Self.normalize(username ?? "")
        guard !name.isEmpty else { return false }
        return knownUsernames.contains { id, username in
            username == name && (overrides[id] ?? (serverUsers[id] != nil))
        }
    }

    private static func normalize(_ name: String) -> String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "@")).lowercased()
    }
}
