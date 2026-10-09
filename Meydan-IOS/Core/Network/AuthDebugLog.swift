import Foundation

/// Only call from DEBUG blocks. Temporary unmasked logging is enabled for diagnosis.
enum AuthDebugLog {
    #if DEBUG
    // Set back to true after diagnosing authentication failures.
    static let masksSensitiveValues = false
    #else
    static let masksSensitiveValues = true
    #endif

    static func presence(_ token: String?) -> String {
        guard let token else { return "present=false, nonEmpty=false, bytes=0" }
        return "present=true, nonEmpty=\(!token.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty), bytes=\(token.utf8.count)"
    }

    /// Reads unverified claims for diagnosis only; never authenticates a user.
    static func tokenSummary(_ token: String, expectedProject: String?, now: Date = Date()) -> String {
        let parts = token.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 3 else { return presence(token) + ", jwtPayload=unreadable" }
        var payload = String(parts[1]).replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        payload += String(repeating: "=", count: (4 - payload.count % 4) % 4)
        guard let data = Data(base64Encoded: payload),
              let claims = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            return presence(token) + ", jwtPayload=unreadable"
        }
        let issuer = claims["iss"] as? String ?? ""
        let source = issuer.hasPrefix("https://securetoken.google.com/") ? "firebase" :
            (["https://accounts.google.com", "accounts.google.com"].contains(issuer) ? "google" :
                (issuer == "https://appleid.apple.com" ? "apple" : "unknown"))
        let projectMatch: String
        if let expectedProject, !expectedProject.isEmpty, source == "firebase" {
            projectMatch = String(issuer == "https://securetoken.google.com/" + expectedProject && claims["aud"] as? String == expectedProject)
        } else { projectMatch = "notApplicable" }
        let expired = (claims["exp"] as? Double).map { String($0 <= now.timeIntervalSince1970) } ?? "unknown"
        return presence(token) + ", source=\(source), expired=\(expired), clientFirebaseProjectMatches=\(projectMatch), signatureVerified=false"
    }

    static func body(_ data: Data?) -> String {
        guard let data, !data.isEmpty else { return "<empty>" }
        guard let object = try? JSONSerialization.jsonObject(with: data),
              let sanitized = try? JSONSerialization.data(withJSONObject: masksSensitiveValues ? redact(object) : object, options: [.prettyPrinted, .sortedKeys]),
              let text = String(data: sanitized, encoding: .utf8) else {
            return "<non-JSON body: \(data.count) bytes>"
        }
        return text
    }

    private static func redact(_ value: Any) -> Any {
        if let dictionary = value as? [String: Any] {
            return dictionary.reduce(into: [String: Any]()) { result, entry in
                let key = entry.key.lowercased().filter { $0.isLetter || $0.isNumber }
                let sensitive = key.contains("token") || key.contains("password") || key.contains("secret")
                    || ["authorization", "cookie", "code", "otp", "ticket", "oldpass", "newpass", "jwt"].contains(key)
                result[entry.key] = sensitive ? "<redacted>" : redact(entry.value)
            }
        }
        if let array = value as? [Any] { return array.map(redact) }
        return value
    }
}
