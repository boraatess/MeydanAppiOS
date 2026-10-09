import Foundation

enum AuthSessionPolicy {
    static func requiresAuthentication(_ url: URL, baseURL: URL) -> Bool {
        guard url.scheme == baseURL.scheme, url.host == baseURL.host, url.port == baseURL.port,
              url.path.hasPrefix(baseURL.path + "/") else { return false }
        let path = String(url.path.dropFirst(baseURL.path.count))
        return !["/auth/login", "/auth/register", "/auth/social-login", "/auth/refresh-token",
                 "/auth/forgot-password", "/auth/verify-reset-code", "/auth/reset-password"].contains(path)
    }

    static func isExpired(_ token: String, now: Date = Date()) -> Bool {
        let parts = token.split(separator: ".")
        guard parts.count == 3 else { return false }
        var payload = String(parts[1]).replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        payload += String(repeating: "=", count: (4 - payload.count % 4) % 4)
        guard let data = Data(base64Encoded: payload),
              let claims = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let exp = claims["exp"] as? Double else { return false }
        // Scheduling hint only. Authentication is always enforced by the server.
        return exp <= now.timeIntervalSince1970 + 30
    }
}
