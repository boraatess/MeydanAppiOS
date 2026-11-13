import Foundation
import SwiftUI

@MainActor
final class NotificationBadgeManager: ObservableObject {
    static let shared = NotificationBadgeManager()

    @Published private(set) var hasUnreadNotifications = false

    private let notificationService: NotificationServiceProtocol

    private init(notificationService: NotificationServiceProtocol = NotificationService.shared) {
        self.notificationService = notificationService
    }

    func setHasUnread(_ hasUnread: Bool) {
        hasUnreadNotifications = hasUnread
    }

    func refresh() async {
        do {
            let response = try await notificationService.fetchNotifications()
            let items = NotificationMapper.deduplicate(response.notifications.map(NotificationMapper.map))
            hasUnreadNotifications = response.unreadCount.map { $0 > 0 } ?? items.contains { !$0.isRead }
        } catch {
            print("DEBUG: Bildirim badge durumu alınamadı: \(error.localizedDescription)")
        }
    }
}

@MainActor
final class NotificationViewModel: ObservableObject {
    @Published private(set) var currentPage = 1
    @Published private(set) var totalPages = 1
    @Published private(set) var isLoadingMore = false
    @Published var loadMoreError: String?
    private var pageLimit = 20
    private var unreadCount: Int?
    var hasMorePages: Bool { currentPage < totalPages }
    @Published var notifications: [NotificationItem] = []
    @Published var isLoading = false
    @Published var errorMessage: String?
    @Published var actionLoadingNotificationId: String?
    @Published var expiredRoomMessage: String?
    @Published var roomAccessMessage: String?

    private let notificationService: NotificationServiceProtocol
    private let roomService: RoomServiceProtocol
    private var markingReadNotificationIds = Set<String>()
    private var isRefreshingRoomStatuses = false

    init(
        notificationService: NotificationServiceProtocol = NotificationService.shared,
        roomService: RoomServiceProtocol = RoomService.shared
    ) {
        self.notificationService = notificationService
        self.roomService = roomService
    }

    var last7DaysNotifications: [NotificationItem] {
        notifications.filter { NotificationMapper.isWithinLastDays($0.createdAt, days: 7) }
    }

    var last30DaysNotifications: [NotificationItem] {
        notifications.filter {
            guard let date = $0.createdAt else { return false }
            let within30 = NotificationMapper.isWithinLastDays(date, days: 30)
            let within7 = NotificationMapper.isWithinLastDays(date, days: 7)
            return within30 && !within7
        }
    }

    var olderNotifications: [NotificationItem] {
        notifications.filter {
            guard let date = $0.createdAt else { return true }
            return !NotificationMapper.isWithinLastDays(date, days: 30)
        }
    }

    func fetchNotifications() {
        Task {
            await loadNotifications()
        }
    }

    func markAsRead(_ notification: NotificationItem) {
        guard let index = notifications.firstIndex(where: { $0.id == notification.id }) else { return }
        let shouldSync = !notifications[index].isRead
        notifications[index].isRead = true
        if shouldSync, let count = unreadCount { unreadCount = max(0, count - 1) }
        NotificationBadgeManager.shared.setHasUnread(unreadCount.map { $0 > 0 } ?? notifications.contains { !$0.isRead })

        guard shouldSync, !markingReadNotificationIds.contains(notification.id) else { return }
        markingReadNotificationIds.insert(notification.id)

        Task {
            defer { markingReadNotificationIds.remove(notification.id) }

            do {
                let response = try await notificationService.markAsRead(id: notification.id)
                try validateActionResponse(response)
                for index in notifications.indices {
                    notifications[index].isRead = true
                }
                unreadCount = 0
                NotificationBadgeManager.shared.setHasUnread(false)
            } catch {
                if let index = notifications.firstIndex(where: { $0.id == notification.id }) {
                    notifications[index].isRead = false
                }
                unreadCount = unreadCount.map { $0 + 1 }
                NotificationBadgeManager.shared.setHasUnread(true)
                errorMessage = error.localizedDescription
                print("DEBUG: Bildirim okundu bilgisi gönderilemedi. notificationId=\(notification.id), error=\(error.localizedDescription)")
            }
        }
    }

    func markAllAsRead() {
        Task {
            _ = await markAllAsReadOnServer()
        }
    }

    func refreshAndMarkAllAsRead() async {
        guard await markAllAsReadOnServer() else { return }
        await loadNotifications()
    }

    func chatDestination(for notification: NotificationItem) async -> ChatDestination? {
        guard notification.buttonStyle == .active,
              notification.actionKind == .openRoom || notification.actionKind == .browseRoom else { return nil }
        guard let roomId = notification.roomId?.trimmingCharacters(in: .whitespacesAndNewlines),
              !roomId.isEmpty else {
            errorMessage = "Bildirim için oda bilgisi bulunamadı."
            return nil
        }

        actionLoadingNotificationId = notification.id
        defer { actionLoadingNotificationId = nil }

        do {
            print("DEBUG: Notification chatDestination başlıyor. notificationId=\(notification.id), roomId=\(roomId), type=\(notification.type ?? "nil")")
            let room = try await roomService.fetchRoom(id: roomId)
            updateRoomStatus(roomId: roomId, status: room.status)
            guard room.status == 1 else {
                expiredRoomMessage = "Bu sohbet odasının süresi dolmuş veya oda sona ermiş."
                return nil
            }

            let resolvedRoomId = room._id.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !resolvedRoomId.isEmpty else {
                errorMessage = "Oda bilgisi bulunamadı."
                print("DEBUG: Notification fetchRoom sonucu room._id boş. requestedRoomId=\(roomId)")
                return nil
            }

            let access = try await RoomAccessHelper.validateAccess(
                roomId: resolvedRoomId,
                roomOwnerUserId: room.host._id
            )
            await showAccessMessageIfNeeded(access?.message)

            print("DEBUG: Notification chatDestination hazırlanıyor. resolvedRoomId=\(resolvedRoomId), title=\(room.title), hostId=\(room.host._id)")
            return ChatDestination(
                roomId: resolvedRoomId,
                roomTitle: room.title,
                roomOwnerUsername: formattedUsername(from: room.host),
                roomOwnerUserId: room.host._id,
                roomOwnerAvatarURL: room.host.profileAvatar
            )
        } catch {
            errorMessage = error.localizedDescription
            return nil
        }
    }

    func profileDestination(for notification: NotificationItem) -> ProfileNavigation? {
        guard notification.buttonStyle == .active,
              notification.actionKind == .openProfile else { return nil }

        let userId = notification.actorUserId?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let username = notification.actorUsername?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

        guard !userId.isEmpty || !username.isEmpty else { return nil }

        return .otherProfile(
            userId: userId,
            name: notification.actorName ?? username,
            username: username
        )
    }

    private func formattedUsername(from host: HostResponse) -> String {
        if !host.username.isEmpty {
            return host.username.hasPrefix("@") ? host.username : "@\(host.username)"
        }

        if !host.fullName.isEmpty {
            return host.fullName
        }

        return "Meydan"
    }

    private func showAccessMessageIfNeeded(_ message: String?) async {
        guard let message = message?.trimmingCharacters(in: .whitespacesAndNewlines),
              !message.isEmpty else { return }

        roomAccessMessage = message
        try? await Task.sleep(nanoseconds: 700_000_000)
        roomAccessMessage = nil
    }

    private func loadNotifications() async {
        guard !isLoading, !isLoadingMore else { return }
        loadMoreError = nil
        isLoading = true
        errorMessage = nil

        do {
            let response = try await notificationService.fetchNotifications(page: 1, limit: 20)
            let mapped = response.notifications.map(NotificationMapper.map)
            notifications = NotificationMapper.deduplicate(mapped)
            currentPage = response.page ?? 1
            totalPages = response.totalPages ?? 1
            pageLimit = response.limit ?? 20
            unreadCount = response.unreadCount
            NotificationBadgeManager.shared.setHasUnread(unreadCount.map { $0 > 0 } ?? notifications.contains { !$0.isRead })
            await refreshRoomStatuses()
            isLoading = false
        } catch {
            isLoading = false
            errorMessage = error.localizedDescription
        }
    }

    func loadNextPage() async {
        guard !isLoading, !isLoadingMore, hasMorePages else { return }
        isLoadingMore = true
        loadMoreError = nil
        defer { isLoadingMore = false }
        do {
            let response = try await notificationService.fetchNotifications(page: currentPage + 1, limit: pageLimit)
            guard let page = response.page, page == currentPage + 1, let pages = response.totalPages else {
                throw NetworkError.serverError(message: "Sayfalama bilgisi doğrulanamadı.")
            }
            notifications = NotificationMapper.deduplicate(notifications + response.notifications.map(NotificationMapper.map))
            currentPage = page
            totalPages = pages
            pageLimit = response.limit ?? pageLimit
            unreadCount = response.unreadCount ?? unreadCount
            NotificationBadgeManager.shared.setHasUnread(unreadCount.map { $0 > 0 } ?? notifications.contains { !$0.isRead })
            await refreshRoomStatuses()
        } catch {
            loadMoreError = error.localizedDescription
        }
    }

    func refreshRoomStatuses() async {
        guard !isRefreshingRoomStatuses else { return }
        isRefreshingRoomStatuses = true
        defer { isRefreshingRoomStatuses = false }

        let roomIds = Set(notifications.compactMap { notification -> String? in
            guard notification.actionKind == .openRoom || notification.actionKind == .expiredRoom || notification.actionKind == .browseRoom,
                  let roomId = notification.roomId?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !roomId.isEmpty else { return nil }
            return roomId
        })
        for roomId in roomIds {
            guard !Task.isCancelled else { return }
            do {
                let room = try await roomService.fetchRoom(id: roomId)
                updateRoomStatus(roomId: roomId, status: room.status)
            } catch {
                // Ağ hatası odanın sona erdiği anlamına gelmez; son bilinen durumu koru.
                continue
            }
        }
    }

    private func updateRoomStatus(roomId: String, status: Int?) {
        for index in notifications.indices where notifications[index].roomId?.trimmingCharacters(in: .whitespacesAndNewlines) == roomId {
            notifications[index].updateRoomStatus(status)
        }
    }

    private func markAllAsReadOnServer() async -> Bool {
        do {
            let response = try await notificationService.markAllAsRead()
            try validateActionResponse(response)
            for index in notifications.indices {
                notifications[index].isRead = true
            }
            unreadCount = 0
            NotificationBadgeManager.shared.setHasUnread(false)
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    private func validateActionResponse(_ response: NotificationActionResponse) throws {
        guard response.success != false else {
            throw NetworkError.serverError(message: response.message ?? "Bildirimler okundu olarak güncellenemedi.")
        }
    }
}
