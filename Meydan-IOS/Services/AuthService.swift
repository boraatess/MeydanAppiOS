import Foundation
import Alamofire
import AuthenticationServices
import FirebaseMessaging
import FirebaseCore
@preconcurrency import GoogleSignIn

// PROTOKOL: Auth işlemleri için hangi fonksiyonların olması gerektiğini tanımlar.
@MainActor
protocol AuthServiceProtocol {
    func login(request: LoginRequest) async throws -> LoginResponse
    func register(request: RegisterRequest) async throws -> RegisterResponse
    func socialLogin(request: SocialLoginRequest) async throws -> LoginResponse
    func forgotPassword(request: ForgotPasswordRequest) async throws -> Empty
    func verifyResetCode(request: VerifyResetCodeRequest) async throws -> VerifyResetCodeResponse
    func resetPassword(request: ResetPasswordRequest) async throws -> Empty
    func confirmMail(request: ConfirmMailRequest) async throws -> ConfirmMailResponse
    func resendConfirmMail(request: ResendConfirmMailRequest) async throws -> ResendConfirmMailResponse
    func getMe() async throws -> MeResponse
    func updateBirthDate(request: UpdateBirthDateRequest) async throws -> Empty
    func updateProfile(request: UpdateProfileRequest) async throws -> MeResponse
    func checkPassword(request: CheckPasswordRequest) async throws -> CheckPasswordResponse
    func setPassword(request: SetPasswordRequest) async throws -> Empty
    func updateEmail(request: UpdateEmailRequest) async throws -> Empty
    func requestEmailUpdate(request: RequestEmailUpdateRequest) async throws -> Empty
    func verifyEmailUpdate(request: VerifyEmailUpdateRequest) async throws -> Empty
    func deleteAccount(ticket: String?) async throws -> Empty
    func createSupport(request: SupportRequest) async throws -> Empty
}

@MainActor
class AuthService: NSObject, AuthServiceProtocol {
    
    static let shared = AuthService()
    private let baseURL = AppConfig.apiBaseURL
    
    private func buildHeaders(for url: String) -> HTTPHeaders {
        var headers: HTTPHeaders = ["Content-Type": "application/json"]
        let publicAuthPaths = [
            "/auth/login", "/auth/register", "/auth/social-login", "/auth/refresh-token",
            "/auth/forgot-password", "/auth/verify-reset-code", "/auth/reset-password"
        ]
        let path = URL(string: url)?.path ?? ""
        let isPublicAuth = publicAuthPaths.contains { path.hasSuffix($0) }
        if !isPublicAuth, let token = TokenStorage.shared.token, !token.isEmpty {
            headers.add(name: "Authorization", value: "Bearer \(token)")
        }
        return headers
    }
    
    // MARK: - Normal Login
    func login(request: LoginRequest) async throws -> LoginResponse {
        if CredentialValidation.containsEmoji(request.identifier) || CredentialValidation.containsEmoji(request.password) {
            throw NetworkError.serverError(message: "E-posta, kullanıcı adı veya parola emoji içeremez.")
        }
        var request = request
        request.fcmToken = request.fcmToken ?? PushNotificationManager.shared.fcmToken
        if request.fcmToken == nil { request.fcmToken = try? await Messaging.messaging().token() }
        let url = "\(baseURL)/auth/login"
        return try await performRequest(url: url, method: .post, parameters: request)
    }
    
    // MARK: - Register
    func register(request: RegisterRequest) async throws -> RegisterResponse {
        if let error = CredentialValidation.emailError(request.email) ?? CredentialValidation.passwordError(request.password) {
            throw NetworkError.serverError(message: error)
        }
        let url = "\(baseURL)/auth/register"
        return try await performRequest(url: url, method: .post, parameters: request)
    }
    
    // MARK: - Social Login
    func socialLogin(request: SocialLoginRequest) async throws -> LoginResponse {
        var request = request
        request.fcmToken = request.fcmToken ?? PushNotificationManager.shared.fcmToken
        if request.fcmToken == nil { request.fcmToken = try? await Messaging.messaging().token() }
        #if DEBUG
        print("DEBUG: [FCM TOKEN CHECK] \(AuthDebugLog.presence(request.fcmToken))")
        print("DEBUG: [ID TOKEN CHECK] \(AuthDebugLog.tokenSummary(request.idToken, expectedProject: FirebaseApp.app()?.options.projectID))")
        #endif
        guard !request.idToken.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw NetworkError.serverError(message: "Sosyal giriş tokenı alınamadı. Lütfen tekrar deneyin.")
        }
        let url = "\(baseURL)/auth/social-login"
        return try await performRequest(url: url, method: .post, parameters: request)
    }
    
    // MARK: - Forgot / Reset Password
    func forgotPassword(request: ForgotPasswordRequest) async throws -> Empty {
        if let error = CredentialValidation.emailError(request.email) {
            throw NetworkError.serverError(message: error)
        }
        let url = "\(baseURL)/auth/forgot-password"
        return try await performRequest(url: url, method: .post, parameters: request)
    }
    
    func verifyResetCode(request: VerifyResetCodeRequest) async throws -> VerifyResetCodeResponse {
        let url = "\(baseURL)/auth/verify-reset-code"
        return try await performRequest(url: url, method: .post, parameters: request)
    }
    
    func resetPassword(request: ResetPasswordRequest) async throws -> Empty {
        if let error = CredentialValidation.passwordError(request.newPassword) {
            throw NetworkError.serverError(message: error)
        }
        let url = "\(baseURL)/auth/reset-password"
        return try await performRequest(url: url, method: .post, parameters: request)
    }
    
    // MARK: - Confirm Mail / Resend Confirm Mail
    func confirmMail(request: ConfirmMailRequest) async throws -> ConfirmMailResponse {
        let url = "\(baseURL)/auth/confirm-mail"
        return try await performRequest(url: url, method: .post, parameters: request)
    }

    func resendConfirmMail(request: ResendConfirmMailRequest) async throws -> ResendConfirmMailResponse {
        let url = "\(baseURL)/auth/resend-otp"
        return try await performRequest(url: url, method: .post, parameters: request)
    }
    
    // MARK: - Me (Current User)
    func getMe() async throws -> MeResponse {
        guard let token = TokenStorage.shared.token, !token.isEmpty else {
            throw NetworkError.serverError(message: "Oturum açmanız gerekiyor.")
        }
        let url = "\(baseURL)/user/me"
        return try await performRequest(url: url, method: .get)
    }
    
    // MARK: - PROFİLE UPDATE SERVİCES-
    // MARK: - Update Birth Date
    func updateBirthDate(request: UpdateBirthDateRequest) async throws -> Empty {
        let url = "\(baseURL)/user/update"
        return try await performRequest(url: url, method: .patch, parameters: request)
    }
    
    func updateProfile(request: UpdateProfileRequest) async throws -> MeResponse {
        let url = "\(baseURL)/user/update"
        return try await performRequest(url: url, method: .patch, parameters: request)
    }

    func checkPassword(request: CheckPasswordRequest) async throws -> CheckPasswordResponse {
        let url = "\(baseURL)/user/check-password"
        return try await performRequest(url: url, method: .post, parameters: request)
    }

    func setPassword(request: SetPasswordRequest) async throws -> Empty {
        if let error = CredentialValidation.passwordError(request.newPass) {
            throw NetworkError.serverError(message: error)
        }
        let url = "\(baseURL)/user/set-password"
        return try await performRequest(url: url, method: .post, parameters: request)
    }

    func updateEmail(request: UpdateEmailRequest) async throws -> Empty {
        if let error = CredentialValidation.emailError(request.newEmail) {
            throw NetworkError.serverError(message: error)
        }
        let url = "\(baseURL)/user/update-email"
        return try await performRequest(url: url, method: .put, parameters: request)
    }

    func requestEmailUpdate(request: RequestEmailUpdateRequest) async throws -> Empty {
        if let error = CredentialValidation.emailError(request.newEmail) {
            throw NetworkError.serverError(message: error)
        }
        let url = "\(baseURL)/user/request-email-update"
        return try await performRequest(url: url, method: .post, parameters: request)
    }

    func verifyEmailUpdate(request: VerifyEmailUpdateRequest) async throws -> Empty {
        if let error = CredentialValidation.emailError(request.newEmail) {
            throw NetworkError.serverError(message: error)
        }
        let url = "\(baseURL)/user/verify-email-update"
        return try await performRequest(url: url, method: .post, parameters: request)
    }

    func deleteAccount(ticket: String?) async throws -> Empty {
        let url = "\(baseURL)/user/delete-account"
        return try await performRequest(url: url, method: .delete, parameters: DisableAccountRequest(ticket: ticket))
    }

    func createSupport(request: SupportRequest) async throws -> Empty {
        let url = "\(baseURL)/support"
        return try await performRequest(url: url, method: .post, parameters: request)
    }
    
    
    // MARK: - Generic Request Helper
    private func performRequest<T, P>(url: String, method: HTTPMethod, parameters: P) async throws -> T
    where T: Decodable & Sendable, P: Encodable & Sendable {
        
        return try await withCheckedThrowingContinuation { continuation in
            APIClient.session.request(url,
                       method: method,
                       parameters: parameters,
                       encoder: JSONParameterEncoder.default,
                       headers: buildHeaders(for: url))
            .validate()
            .responseData { response in
                #if DEBUG
                print("DEBUG: [\(method.rawValue)] \(url)")
                print("DEBUG: [REQUEST BODY] \(AuthDebugLog.body(response.request?.httpBody))")
                print("DEBUG: Response Code: \(response.response?.statusCode ?? 0)")
                print("DEBUG: [RESPONSE BODY] \(AuthDebugLog.body(response.data))")
                #endif

                switch response.result {
                case .success(let data):
                    do {
                        let decoded = try JSONDecoder().decode(T.self, from: data)
                        #if DEBUG
                        if let authResponse = decoded as? LoginResponse {
                            print("DEBUG: [AUTH RESPONSE] \(url)")
                            print("DEBUG: [FIREBASE TOKEN CHECK] \(AuthDebugLog.presence(authResponse.firebaseToken))")
                            print("DEBUG: [ACCESS TOKEN CHECK] \(AuthDebugLog.presence(authResponse.token))")
                            print("DEBUG: [REFRESH TOKEN CHECK] \(AuthDebugLog.presence(authResponse.refreshToken))")
                        }
                        #endif
                        continuation.resume(returning: decoded)
                    } catch {
                        #if DEBUG
                        print("ERROR: Decoding error for \(T.self): \(error)")
                        #endif
                        continuation.resume(throwing: NetworkError.serverError(message: "Sunucu yanıtı çözümlenemedi."))
                    }
                case .failure(let afError):
                    print("ERROR: Request failed with error: \(afError.localizedDescription)")
                    if let data = response.data {
                        // 1) Önce { "errors": [ ... ] }
                        if let arrayError = try? JSONDecoder().decode(ErrorArrayResponse.self, from: data),
                           let first = arrayError.errors.first, !first.isEmpty {
                            continuation.resume(throwing: NetworkError.serverError(message: first))
                            return
                        }
                        // 2) Sonra { message, error }
                        if let errorResponse = try? JSONDecoder().decode(ErrorResponse.self, from: data) {
                            let message = errorResponse.message ?? errorResponse.error ?? afError.localizedDescription
                            continuation.resume(throwing: NetworkError.serverError(message: message))
                        } else {
                            let raw = String(data: data, encoding: .utf8) ?? afError.localizedDescription
                            continuation.resume(throwing: NetworkError.serverError(message: raw))
                        }
                    } else {
                        continuation.resume(throwing: NetworkError.serverError(message: afError.localizedDescription))
                    }
                }
            }
        }
    }
    
    // Overload for requests without a body (e.g., GET /user/me)
    private func performRequest<T>(url: String, method: HTTPMethod) async throws -> T where T: Decodable & Sendable {
        return try await withCheckedThrowingContinuation { continuation in
            APIClient.session.request(url,
                       method: method,
                       headers: buildHeaders(for: url)) // Authorization header handled globally
            .validate()
            .responseData { response in
                #if DEBUG
                print("DEBUG: [\(method.rawValue)] \(url)")
                print("DEBUG: [REQUEST BODY] \(AuthDebugLog.body(response.request?.httpBody))")
                print("DEBUG: Response Code: \(response.response?.statusCode ?? 0)")
                print("DEBUG: [RESPONSE BODY] \(AuthDebugLog.body(response.data))")
                #endif

                switch response.result {
                case .success(let data):
                    do {
                        let decoded = try JSONDecoder().decode(T.self, from: data)
                        #if DEBUG
                        if let authResponse = decoded as? LoginResponse {
                            print("DEBUG: [AUTH RESPONSE] \(url)")
                            print("DEBUG: [FIREBASE TOKEN CHECK] \(AuthDebugLog.presence(authResponse.firebaseToken))")
                            print("DEBUG: [ACCESS TOKEN CHECK] \(AuthDebugLog.presence(authResponse.token))")
                            print("DEBUG: [REFRESH TOKEN CHECK] \(AuthDebugLog.presence(authResponse.refreshToken))")
                        }
                        #endif
                        continuation.resume(returning: decoded)
                    } catch {
                        #if DEBUG
                        print("ERROR: Decoding error for \(T.self): \(error)")
                        #endif
                        continuation.resume(throwing: NetworkError.serverError(message: "Sunucu yanıtı çözümlenemedi."))
                    }
                case .failure(let afError):
                    print("ERROR: Request failed with error: \(afError.localizedDescription)")
                    if let data = response.data {
                        if let arrayError = try? JSONDecoder().decode(ErrorArrayResponse.self, from: data),
                           let first = arrayError.errors.first, !first.isEmpty {
                            continuation.resume(throwing: NetworkError.serverError(message: first))
                            return
                        }
                        if let errorResponse = try? JSONDecoder().decode(ErrorResponse.self, from: data) {
                            let message = errorResponse.message ?? errorResponse.error ?? afError.localizedDescription
                            continuation.resume(throwing: NetworkError.serverError(message: message))
                        } else {
                            let raw = String(data: data, encoding: .utf8) ?? afError.localizedDescription
                            continuation.resume(throwing: NetworkError.serverError(message: raw))
                        }
                    } else {
                        continuation.resume(throwing: NetworkError.serverError(message: afError.localizedDescription))
                    }
                }
            }
        }
    }
}

// Google'ın giriş ekranını sunabilmesi için bir extension
@MainActor
extension UIApplication {
    func topViewController() async -> UIViewController? {
        let keyWindow = self.connectedScenes
            .first(where: { $0 is UIWindowScene })
            .flatMap({ $0 as? UIWindowScene })?.windows
            .first(where: \.isKeyWindow)
        
        var topController = keyWindow?.rootViewController
        while let presentedViewController = topController?.presentedViewController {
            topController = presentedViewController
        }
        return topController
    }
}
