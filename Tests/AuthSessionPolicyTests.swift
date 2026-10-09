import Foundation

@main
struct AuthSessionPolicyTests {
    static func main() throws {
        let base = URL(string: "https://api.example.com/api/v1")!
        for path in ["/auth/login", "/auth/register", "/auth/social-login", "/auth/refresh-token", "/auth/forgot-password"] {
            precondition(!AuthSessionPolicy.requiresAuthentication(URL(string: base.absoluteString + path)!, baseURL: base))
        }
        for path in ["/user/me", "/hobbies/all", "/auth/confirm-mail", "/auth/resend-otp", "/rooms/home?page=1"] {
            precondition(AuthSessionPolicy.requiresAuthentication(URL(string: base.absoluteString + path)!, baseURL: base))
        }
        for url in ["https://other.example.com/api/v1/user/me", "http://api.example.com/api/v1/user/me", "https://api.example.com/api/v10/user/me"] {
            precondition(!AuthSessionPolicy.requiresAuthentication(URL(string: url)!, baseURL: base))
        }
        func token(exp: Int) -> String {
            let payload = Data("{\"exp\":\(exp)}".utf8).base64EncodedString().replacingOccurrences(of: "=", with: "")
            return "header.\(payload).signature"
        }
        let now = Date(timeIntervalSince1970: 1000)
        precondition(AuthSessionPolicy.isExpired(token(exp: 900), now: now))
        precondition(AuthSessionPolicy.isExpired(token(exp: 1020), now: now))
        precondition(!AuthSessionPolicy.isExpired(token(exp: 2000), now: now))
        precondition(!AuthSessionPolicy.isExpired("opaque-token", now: now))
        let response = try JSONDecoder().decode(LoginResponse.self, from: Data(#"{"success":true,"data":{"tokens":{"access_token":"new-access","refresh_token":"new-refresh"}}}"#.utf8))
        precondition(response.token == "new-access" && response.refreshToken == "new-refresh")
        let body = try JSONEncoder().encode(["refreshToken": "example"])
        let encoded = try JSONSerialization.jsonObject(with: body) as? [String: String]
        precondition(encoded == ["refreshToken": "example"])
        print("Auth route, expiry and refresh contract checks passed.")
    }
}
