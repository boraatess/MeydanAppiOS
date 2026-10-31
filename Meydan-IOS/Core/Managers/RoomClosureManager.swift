import Foundation
import UIKit
import FirebaseDatabase

/// Eski istemci taraflı kapanma akışı korunur; kapanmayı artık backend yönetir.
@MainActor
final class RoomClosureManager {
    static let shared = RoomClosureManager()

    private let isClientScheduledClosureEnabled = false

    private var closureTasks: [String: Task<Void, Never>] = [:]
    private var backgroundTaskIds: [String: UIBackgroundTaskIdentifier] = [:]

    private init() {}

    /// Odanın kapanmasını 5 dakika sonraya zamanlar.
    /// - Parameters:
    ///   - roomId: Kapatılacak odanın ID'si
    ///   - hostUsername: Odayı kapatan kullanıcının kullanıcı adı
    func scheduleRoomClosure(roomId: String, hostUsername: String? = nil) {
        // Backend, yayıncının ayrılma isteğinde closeDeadline oluşturur ve odayı kapatır.
        // Yerel görev ve RTDB yazıları sunucunun durumuyla yarışmamalı.
        guard isClientScheduledClosureEnabled else { return }
        cancelScheduledClosure(for: roomId)

        // Arka plan görevi talep ederek iOS uygulamanın arkada bir süre daha çalışmasına izin versin
        let bgTask = UIApplication.shared.beginBackgroundTask(withName: "RoomClosure_\(roomId)") { [weak self] in
            Task { @MainActor in
                self?.endBackgroundTask(for: roomId)
            }
        }
        backgroundTaskIds[roomId] = bgTask

        // Firebase RTDB'ye odanın "closing" durumunda olduğunu ve 5 dk sonra kapanacağını yaz
        let closeDeadlineMillis = Date().addingTimeInterval(300).timeIntervalSince1970 * 1000
        let statusRef = Database.database().reference().child("rooms").child(roomId).child("status")
        var statusData: [String: Any] = [
            "state": "closing",
            "closeDeadline": closeDeadlineMillis
        ]
        if let hostUsername {
            statusData["closedBy"] = hostUsername
        }
        statusRef.setValue(statusData)

        let task = Task { [weak self] in
            // 5 dakika bekle
            try? await Task.sleep(nanoseconds: 300 * 1_000_000_000)

            guard !Task.isCancelled else { return }

            do {
                print("DEBUG: 5 dakika doldu, oda sonlandırılıyor: \(roomId)")
                _ = try await RoomService.shared.endRoom(id: roomId)
                // Firebase durumunu da closed yap
                try await statusRef.setValue([
                    "state": "closed",
                    "closedBy": hostUsername ?? ""
                ])
            } catch {
                print("DEBUG: Zamanlanmış oda sonlandırma başarısız: \(error.localizedDescription)")
            }

            self?.cleanup(roomId: roomId)
        }

        closureTasks[roomId] = task
    }

    /// Oda sahibi 5 dakika dolmadan odaya geri dönerse zamanlayıcıyı ve "closing" durumunu iptal eder.
    func cancelScheduledClosure(for roomId: String) {
        if let existingTask = closureTasks[roomId] {
            existingTask.cancel()
            closureTasks.removeValue(forKey: roomId)
            print("DEBUG: Oda sahibi odaya döndü veya işlem iptal edildi. Zamanlayıcı durduruldu: \(roomId)")

            // Firebase durumunu tekrar active yap
            let statusRef = Database.database().reference().child("rooms").child(roomId).child("status")
            statusRef.setValue([
                "state": "active"
            ])
        }
        endBackgroundTask(for: roomId)
    }

    private func cleanup(roomId: String) {
        closureTasks.removeValue(forKey: roomId)
        endBackgroundTask(for: roomId)
    }

    private func endBackgroundTask(for roomId: String) {
        if let bgTask = backgroundTaskIds.removeValue(forKey: roomId), bgTask != .invalid {
            UIApplication.shared.endBackgroundTask(bgTask)
        }
    }
}
