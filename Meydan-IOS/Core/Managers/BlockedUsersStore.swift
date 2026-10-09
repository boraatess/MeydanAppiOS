import Foundation
import Combine

@MainActor
final class BlockedUsersStore: ObservableObject {
    static let shared = BlockedUsersStore()
    @Published private(set) var filter = BlockedUsersFilter()
    @Published private(set) var isReady = false
    @Published private(set) var errorMessage: String?
    private var sessionToken: UUID?
    private var refreshTask: Task<Void, Never>?
    private var generation = UUID()

    func reset() {
        generation = UUID()
        refreshTask?.cancel()
        refreshTask = nil
        sessionToken = nil
        filter = BlockedUsersFilter()
        isReady = false
        errorMessage = nil
    }

    func refresh() async {
        guard let token = TokenStorage.shared.token, !token.isEmpty else {
            reset()
            return
        }
        if sessionToken != TokenStorage.shared.generation {
            reset()
            sessionToken = TokenStorage.shared.generation
        }
        if let refreshTask { await refreshTask.value; return }
        let sessionGeneration = TokenStorage.shared.generation
        let generation = generation
        let task = Task { @MainActor in
            do {
                let response = try await UserService.shared.getBlockedUsers()
                guard !Task.isCancelled, self.generation == generation,
                      TokenStorage.shared.generation == sessionGeneration else { return }
                filter.replaceServerUsers(response.blockedUsers.map { ($0.id, $0.username ?? "") })
                isReady = true
                errorMessage = nil
            } catch {
                guard !Task.isCancelled, self.generation == generation else { return }
                errorMessage = "Engellenen kullanıcı listesi yüklenemedi. Lütfen tekrar deneyin."
            }
        }
        refreshTask = task
        await task.value
        if self.generation == generation { refreshTask = nil }
    }

    func setBlocked(_ blocked: Bool, userId: String, username: String? = nil) {
        guard let token = TokenStorage.shared.token, !token.isEmpty else { return }
        if sessionToken != TokenStorage.shared.generation {
            reset()
            sessionToken = TokenStorage.shared.generation
        }
        filter.setBlocked(blocked, userId: userId, username: username)
        for key in ["home.data", "discover.data", "favorites.streamers", "otherUserProfile.\(userId)"] {
            AppMemoryCache.shared.removeValue(forKey: key)
        }
    }

    func allows(userId: String?, username: String? = nil) -> Bool {
        isReady && !filter.contains(userId: userId, username: username)
    }
}
