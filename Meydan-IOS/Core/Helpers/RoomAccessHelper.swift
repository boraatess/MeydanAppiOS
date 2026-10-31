import Foundation

@MainActor
enum RoomAccessHelper {
    static func validateAccess(
        roomId: String,
        roomOwnerUserId: String? = nil
    ) async throws -> RoomAccessResponse? {
        let trimmedRoomId = roomId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedRoomId.isEmpty else {
            throw NetworkError.serverError(message: "Oda bilgisi bulunamadı.")
        }

        let blockedUsers = BlockedUsersStore.shared
        if !blockedUsers.isReady { await blockedUsers.refresh() }
        guard blockedUsers.isReady else {
            throw NetworkError.serverError(message: "Engellenen kullanıcı listesi doğrulanamadı. Lütfen tekrar deneyin.")
        }
        if let roomOwnerUserId, !blockedUsers.allows(userId: roomOwnerUserId) {
            throw NetworkError.serverError(message: "Engellediğiniz kullanıcının yayınına katılamazsınız.")
        }

        // The v1 API authorizes admission in POST /rooms/viewers/join.
        // ChatViewModel performs that mutation once and handles rejection before enabling chat.
        return nil
    }
}
