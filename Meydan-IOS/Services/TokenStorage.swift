import Foundation
import KeychainAccess

final class TokenStorage: @unchecked Sendable {
    static let shared = TokenStorage()
    private init() {}
    private let lock = NSRecursiveLock()
    private let keychain = Keychain(service: "com.meydanapp.token")
    private var revision = UUID()

    var generation: UUID {
        lock.lock(); defer { lock.unlock() }
        return revision
    }
    var token: String? {
        get {
            lock.lock(); defer { lock.unlock() }
            return try? keychain.getString("jwt_token")
        }
        set {
            lock.lock(); defer { lock.unlock() }
            revision = UUID()
            if let newValue, !newValue.isEmpty { try? keychain.set(newValue, key: "jwt_token") }
            else { try? keychain.remove("jwt_token") }
            UserDefaults.standard.removeObject(forKey: "auth.token")
        }
    }
    var refreshToken: String? {
        lock.lock(); defer { lock.unlock() }
        return try? keychain.getString("refresh_token")
    }
    func save(accessToken: String, refreshToken: String?, rotating: Bool = false) throws {
        lock.lock(); defer { lock.unlock() }
        if let refreshToken, !refreshToken.isEmpty { try keychain.set(refreshToken, key: "refresh_token") }
        else { try keychain.remove("refresh_token") }
        try keychain.set(accessToken, key: "jwt_token")
        if !rotating { revision = UUID() }
        UserDefaults.standard.removeObject(forKey: "auth.token")
    }
    func clear() {
        lock.lock(); defer { lock.unlock() }
        token = nil
        try? keychain.remove("refresh_token")
    }
}
