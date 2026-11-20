import Foundation
import AuthenticationServices
@preconcurrency import GoogleSignIn
import FirebaseAuth
import UIKit

@MainActor
enum AuthPresentation {
    static func topViewController() -> UIViewController? {
        guard let scene = UIApplication.shared.connectedScenes
            .compactMap({ $0 as? UIWindowScene })
            .first(where: { $0.activationState == .foregroundActive }),
              let root = scene.windows.first(where: \.isKeyWindow)?.rootViewController else {
            return nil
        }
        return topViewController(from: root)
    }

    private static func topViewController(from controller: UIViewController) -> UIViewController {
        if let presented = controller.presentedViewController {
            return topViewController(from: presented)
        }
        if let navigation = controller as? UINavigationController,
           let visible = navigation.visibleViewController {
            return topViewController(from: visible)
        }
        if let tabBar = controller as? UITabBarController,
           let selected = tabBar.selectedViewController {
            return topViewController(from: selected)
        }
        return controller
    }
}

@MainActor
class LoginViewModel: ObservableObject {

    @Published var credential = ""
    @Published var password = ""

    // Özel hata mesajları
    @Published var credentialError: String?
    @Published var passwordError: String?
    @Published var generalErrorMessage: String?

    // Durum yönetimi
    @Published var isLoading = false
    @Published var loadingMessage = "Giriş yapılıyor…"
    @Published var isLoggedIn: Bool = false

    private let authService: AuthServiceProtocol
    private let authManager: AuthenticationManager
    private var appleSignInCoordinator: AppleSignInCoordinator?
    private let authFlowState: AuthenticationFlowState

    init(authService: AuthServiceProtocol, authManager: AuthenticationManager, authFlowState: AuthenticationFlowState) {
        self.authService = authService
        self.authManager = authManager
        self.authFlowState = authFlowState
    }

    private func clearErrors() {
        credentialError = nil
        passwordError = nil
        generalErrorMessage = nil
    }

    func login() async {
        guard !isLoading else { return }
        loadingMessage = "Giriş yapılıyor…"
        clearErrors()
        var hasClientError = false

        if credential.isEmpty {
            credentialError = "Lütfen kullanıcı adı, e-posta veya telefon girin."
            hasClientError = true
        }
        if password.isEmpty {
            passwordError = "Lütfen parolanızı girin."
            hasClientError = true
        }

        if CredentialValidation.containsEmoji(credential) {
            credentialError = "Kullanıcı adı, e-posta veya telefon emoji içeremez."
            hasClientError = true
        }
        if let error = CredentialValidation.passwordError(password) {
            passwordError = error
            hasClientError = true
        }
        if hasClientError { return }

        isLoading = true
        defer { isLoading = false }

        do {
            let request = LoginRequest(identifier: credential, password: password)
            let response = try await authService.login(request: request)

            // Email doğrulama kontrolü
            if let isVerified = response.emailVerified, isVerified == false {
                if let token = response.token, !token.isEmpty { try TokenStorage.shared.save(accessToken: token, refreshToken: response.refreshToken) }
                navigateToMailVerification(email: response.user?.email)
                return
            }

            try await handleSuccess(response: response)

        } catch let error as NetworkError {
            if case .serverError(let message) = error {
                let lowerMessage = message.lowercased()

                // Email doğrulanmamış mesajı yakala ve OTP ekranına yönlendir
                if lowerMessage.contains("verify") || lowerMessage.contains("aktivasyon") || lowerMessage.contains("doğrula") {
                    navigateToMailVerification()
                } else if lowerMessage.contains("password") || lowerMessage.contains("parola") || lowerMessage.contains("şifre") || lowerMessage.contains("credential") || lowerMessage.contains("invalid login") {
                    passwordError = "E-posta veya parola hatalı."
                } else if lowerMessage.contains("user") || lowerMessage.contains("kullanıcı") || lowerMessage.contains("email") {
                    credentialError = "Giriş bilgileri doğrulanamadı. Lütfen bilgilerinizi kontrol edin."
                } else {
                    generalErrorMessage = "Giriş yapılamadı. Lütfen bilgilerinizi kontrol edip tekrar deneyin."
                }
            } else {
                generalErrorMessage = "Giriş sırasında bir sorun oluştu. Lütfen tekrar deneyin."
            }
        } catch {
            generalErrorMessage = "Giriş sırasında bir sorun oluştu. Lütfen tekrar deneyin."
        }
    }

    // MARK: - Social Login Actions (Tetikleyiciler)
    func signInWithGoogle() async {
        guard !isLoading else { return }
        isLoading = true
        loadingMessage = "Google ile giriş yapılıyor…"
        clearErrors()

        do {
            guard let rootViewController = AuthPresentation.topViewController() else {
                throw NetworkError.unknown(URLError(.cannotFindHost))
            }

            let result = try await GIDSignIn.sharedInstance.signIn(withPresenting: rootViewController)

            guard let googleIdToken = result.user.idToken?.tokenString, !googleIdToken.isEmpty else {
                throw NetworkError.serverError(message: "Google ID Token alınamadı.")
            }

            /*
            // Firebase'e sign-in yap
            let credential = GoogleAuthProvider.credential(
                withIDToken: googleIdToken,
                accessToken: result.user.accessToken.tokenString
            )
           _ = try await Auth.auth().signIn(with: credential)
            */
            #if DEBUG
            print("DEBUG: [SOCIAL AUTH] provider=google, tokenSource=google")
            #endif
            await sendSocialTokenToBackend(provider: "google", idToken: googleIdToken)

        } catch {
            let message = error.localizedDescription.lowercased()
            if !message.contains("cancel") && !message.contains("iptal") {
                generalErrorMessage = "Google ile giriş yapılamadı. Lütfen tekrar deneyin."
            }
            isLoading = false
        }
    }

    func signInWithApple() async {
        guard !isLoading else { return }
        isLoading = true
        loadingMessage = "Apple ile giriş yapılıyor…"
        clearErrors()

        appleSignInCoordinator = AppleSignInCoordinator()

        do {
            if let appleResult = try await appleSignInCoordinator?.signIn() {
                await sendSocialTokenToBackend(provider: "apple", idToken: appleResult.token, fullName: appleResult.fullName)
            } else {
                isLoading = false
            }
        } catch {
            generalErrorMessage = "Apple girişi başarısız: \(error.localizedDescription)"
            isLoading = false
        }
    }

    func handleAppleSignIn(result: Result<ASAuthorization, Error>) async {
        isLoading = true
        clearErrors()
        switch result {
        case .success(let authorization):
            guard let credential = authorization.credential as? ASAuthorizationAppleIDCredential,
                  let tokenData = credential.identityToken,
                  let idToken = String(data: tokenData, encoding: .utf8) else {
                generalErrorMessage = "Apple ID Token alınamadı."
                isLoading = false
                return
            }
            await sendSocialTokenToBackend(provider: "apple", idToken: idToken, fullName: credential.fullName.map { PersonNameComponentsFormatter().string(from: $0) })
        case .failure(let error):
            // Ignore user-cancelled errors silently
            if let authError = error as? ASAuthorizationError, authError.code == .canceled {
                // no UI error
            } else {
                // Optionally, you can log or set a subtle message, but avoid red error UI
                print("Apple sign-in failed: \(error.localizedDescription)")
            }
            isLoading = false
        }
    }

    // MARK: - Helpers
    private func sendSocialTokenToBackend(provider: String, idToken: String, fullName: String? = nil) async {

        let backendProvider = provider.trimmingCharacters(in: .whitespacesAndNewlines)
        let request = SocialLoginRequest(idToken: idToken, provider: backendProvider, fullName: fullName)
        #if DEBUG
        print("DEBUG: [SOCIAL AUTH] request provider=\(backendProvider)")
        #endif

        do {
            let response = try await authService.socialLogin(request: request)

            if let isVerified = response.emailVerified, isVerified == false {
                if let token = response.token, !token.isEmpty { try TokenStorage.shared.save(accessToken: token, refreshToken: response.refreshToken) }
                navigateToMailVerification(email: response.user?.email)
                isLoading = false
                return
            }

            try await handleSuccess(response: response, preserveFirebaseSession: provider == "google")
        } catch let error as NetworkError {
            let lower = error.localizedDescription.lowercased()
            if lower.contains("verify") || lower.contains("aktivasyon") || lower.contains("doğrula") {
                navigateToMailVerification()
            } else if lower.contains("token") || lower.contains("firebase") || lower.contains("apple") || lower.contains("google") || lower.contains("401") {
                // Teknik detayı göstermeden genel bir mesaj göster
                generalErrorMessage = "Sosyal giriş başarısız. Lütfen tekrar deneyin."
            } else {
                generalErrorMessage = "Bir şeyler ters gitti. Lütfen tekrar deneyin."
            }
        } catch {
            generalErrorMessage = "Giriş sırasında bir sorun oluştu. Lütfen tekrar deneyin."
        }

        isLoading = false
    }

    private func handleSuccess(response: LoginResponse, preserveFirebaseSession: Bool = false) async throws {
        guard let token = response.token, !token.isEmpty else {
            generalErrorMessage = "Giriş tamamlanamadı. Lütfen tekrar deneyin."
            isLoggedIn = false
            return
        }

        try await FirebaseAuthSessionManager.signInIfNeeded(withCustomToken: response.firebaseToken, preserveExistingSession: preserveFirebaseSession)
        try authManager.login(token: token, refreshToken: response.refreshToken)
        isLoading = false
        print("Giriş başarılı: \(response.message ?? "")")
        isLoggedIn = true
    }

    private func navigateToMailVerification(email: String? = nil) {
        let targetEmail = (email ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let resolved = targetEmail.isEmpty ? resolvedEmail() : targetEmail
        guard !resolved.isEmpty else {
            generalErrorMessage = "E-posta doğrulaması gerekiyor. Lütfen e-posta adresinizle giriş yapın."
            return
        }
        authFlowState.navigate(to: .activationOTP(email: resolved))
    }

    private func resolvedEmail() -> String {
        if credential.contains("@") {
            return credential
        } else {
            return ""
        }
    }
}
