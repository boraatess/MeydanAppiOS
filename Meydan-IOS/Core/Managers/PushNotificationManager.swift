import Foundation
import UIKit
import UserNotifications
import FirebaseMessaging

@MainActor
final class PushNotificationManager: ObservableObject {
    static let shared = PushNotificationManager()

    @Published private(set) var fcmToken: String?
    @Published private(set) var subscribedRoomIds: Set<String> = []
    @Published private(set) var permissionGranted = false

    private let notificationService: NotificationServiceProtocol
    private let subscribedRoomsKey = "subscribedRoomNotificationIds"

    private init(notificationService: NotificationServiceProtocol = NotificationService.shared) {
        self.notificationService = notificationService
        loadSubscribedRooms()
    }

    func updateFCMToken(_ token: String?) {
        guard let token, !token.isEmpty, token != fcmToken else { return }
        fcmToken = token
        Task {
            await syncTokenWithBackend()
        }
    }

    func requestPermissionAndRegister(openSettingsIfDenied: Bool = false) async {
        let center = UNUserNotificationCenter.current()
        var settings = await center.notificationSettings()
        do {
            if settings.authorizationStatus == .notDetermined {
                _ = try await center.requestAuthorization(options: [.alert, .badge, .sound])
                settings = await center.notificationSettings()
            }
            permissionGranted = [.authorized, .provisional, .ephemeral].contains(settings.authorizationStatus)
            guard permissionGranted else {
                if openSettingsIfDenied, settings.authorizationStatus == .denied,
                   let url = URL(string: UIApplication.openSettingsURLString) {
                    await UIApplication.shared.open(url)
                }
                return
            }
            UIApplication.shared.registerForRemoteNotifications()
            // FCM needs the APNs token. The delegate resumes registration when it arrives.
            guard Messaging.messaging().apnsToken != nil else { return }
            fcmToken = try await Messaging.messaging().token()
            await syncTokenWithBackend()
        } catch {
            print("DEBUG: Bildirim kaydı tamamlanamadı: \(error.localizedDescription)")
        }
    }

    func refreshPermissionAndRegistration() async {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        permissionGranted = [.authorized, .provisional, .ephemeral].contains(settings.authorizationStatus)
        if permissionGranted {
            await requestPermissionAndRegister()
        }
    }

    func syncTokenWithBackend() async {
        guard let token = fcmToken,
              TokenStorage.shared.token != nil else { return }

        do {
            let request = FCMSubscribeRequest(fcmToken: token)
            let response = try await notificationService.subscribeFCM(request: request)
            try validateRoomSubscription(response)
            print("DEBUG: FCM token backend'e kaydedildi.")
        } catch {
            print("DEBUG: FCM token kaydı başarısız: \(error.localizedDescription)")
        }
    }

    func isSubscribedToRoom(_ roomId: String) -> Bool {
        subscribedRoomIds.contains(roomId)
    }

    func subscribeToRoom(roomId: String) async throws {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        permissionGranted = [.authorized, .provisional, .ephemeral].contains(settings.authorizationStatus)
        guard permissionGranted else {
            throw NetworkError.serverError(message: "Bildirim izni kapalı. Ayarlar'dan Meydan bildirimlerine izin verin.")
        }
        let request = RoomNotificationRequest(fcmToken: "", roomId: roomId)
        let response = try await notificationService.subscribeRoom(request: request)
        try validateRoomSubscription(response)
        subscribedRoomIds.insert(roomId)
        persistSubscribedRooms()
    }

    func unsubscribeFromRoom(roomId: String) async throws {
        let request = RoomNotificationRequest(fcmToken: "", roomId: roomId)
        let response = try await notificationService.unsubscribeRoom(request: request)
        try validateRoomSubscription(response)
        subscribedRoomIds.remove(roomId)
        persistSubscribedRooms()
    }

    func toggleRoomSubscription(roomId: String) async throws {
        if isSubscribedToRoom(roomId) {
            try await unsubscribeFromRoom(roomId: roomId)
        } else {
            try await subscribeToRoom(roomId: roomId)
        }
    }

    private func resolveFCMToken() async throws -> String {
        if let token = fcmToken, !token.isEmpty {
            return token
        }

        let token = try await Messaging.messaging().token()
        fcmToken = token
        await syncTokenWithBackend()
        return token
    }

    private func validateRoomSubscription(_ response: NotificationActionResponse) throws {
        guard response.success != false else {
            throw NetworkError.serverError(message: response.message ?? "Bildirim tercihi güncellenemedi.")
        }
    }

    private func loadSubscribedRooms() {
        if let saved = UserDefaults.standard.array(forKey: subscribedRoomsKey) as? [String] {
            subscribedRoomIds = Set(saved)
        }
    }

    private func persistSubscribedRooms() {
        UserDefaults.standard.set(Array(subscribedRoomIds), forKey: subscribedRoomsKey)
    }
}
