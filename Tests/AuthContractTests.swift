import Foundation

@main
struct AuthContractTests {
    static func main() throws {
        let socialAccountAction = try JSONEncoder().encode(DisableAccountRequest(ticket: nil))
        let socialAccountJSON = try JSONSerialization.jsonObject(with: socialAccountAction) as! [String: Any]
        precondition(socialAccountJSON.isEmpty)
        let passwordAccountAction = try JSONEncoder().encode(DisableAccountRequest(ticket: "verified-ticket"))
        let passwordAccountJSON = try JSONSerialization.jsonObject(with: passwordAccountAction) as! [String: Any]
        precondition(passwordAccountJSON["ticket"] as? String == "verified-ticket")
        let login = LoginRequest(identifier: "test", password: "secret-password", fcmToken: "push-secret")
        let loginData = try JSONEncoder().encode(login)
        let loginJSON = try JSONSerialization.jsonObject(with: loginData) as! [String: Any]
        precondition(loginJSON["fcm_token"] as? String == "push-secret")
        let social = SocialLoginRequest(idToken: "identity-secret", provider: "apple", fcmToken: "push-secret", fullName: "Test")
        let socialData = try JSONEncoder().encode(social)
        let socialJSON = try JSONSerialization.jsonObject(with: socialData) as! [String: Any]
        precondition(socialJSON["id_token"] as? String == "identity-secret")
        precondition(socialJSON["idToken"] == nil)
        precondition(socialJSON["fullName"] as? String == "Test")
        let logs = AuthDebugLog.body(loginData) + AuthDebugLog.body(socialData)
        for secret in ["secret-password", "push-secret", "identity-secret"] { precondition(logs.contains(secret) == !AuthDebugLog.masksSensitiveValues) }
        let nested = Data(#"{"data":{"accessToken":"hidden","items":[{"resetToken":"hidden"}]}}"#.utf8)
        precondition(AuthDebugLog.body(nested).contains("hidden") == !AuthDebugLog.masksSensitiveValues)
        precondition(!AuthDebugLog.body(Data("raw-secret".utf8)).contains("raw-secret"))
        for json in [#"{"token":"session"}"#, #"{"data":{"accessToken":"session"}}"#] {
            let response = try JSONDecoder().decode(LoginResponse.self, from: Data(json.utf8))
            precondition(response.token == "session")
        }
        let registered = try JSONDecoder().decode(RegisterResponse.self, from: Data(#"{"success":true,"message":"Registered","data":{"tokens":{"access_token":"access-example","refresh_token":"refresh-example"},"user":{"id":"user-example","email":"user@example.com","email_verified":false,"is_onboarded":false}}}"#.utf8))
        precondition(registered.token == "access-example")
        precondition(registered.refreshToken == "refresh-example")
        precondition(registered.user?.id == "user-example")
        precondition(registered.user?.email == "user@example.com")
        precondition(registered.emailVerified == false)
        precondition(registered.user?.isOnboarded == false)
        precondition(AuthDebugLog.presence(nil).contains("present=false"))
        precondition(AuthDebugLog.presence("").contains("nonEmpty=false"))
        let claims = Data(#"{"iss":"https://securetoken.google.com/test-project","aud":"test-project","exp":2000,"email":"hidden-email","sub":"hidden-user"}"#.utf8)
        let payload = claims.base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
        let jwt = "header." + payload + ".signature"
        let summary = AuthDebugLog.tokenSummary(jwt, expectedProject: "test-project", now: Date(timeIntervalSince1970: 1000))
        precondition(summary.contains("source=firebase") && summary.contains("expired=false") && summary.contains("clientFirebaseProjectMatches=true"))
        precondition(!summary.contains("hidden-email") && !summary.contains("hidden-user") && !summary.contains(jwt))
        precondition(AuthDebugLog.tokenSummary(jwt, expectedProject: "other", now: Date(timeIntervalSince1970: 3000)).contains("expired=true, clientFirebaseProjectMatches=false"))
        print("Auth request encoding, token decoding and log masking configuration checks passed.")
    }
}
