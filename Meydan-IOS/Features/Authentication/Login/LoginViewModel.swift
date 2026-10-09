import Foundation
import AuthenticationServices
@preconcurrency import GoogleSignIn
import FirebaseAuth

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
        
        do {
            let request = LoginRequest(identifier: credential, password: password)
            let response = try await authService.login(request: request)
            
            // Email doğrulama kontrolü
            if let isVerified = response.emailVerified, isVerified == false {
                if let token = response.token, !token.isEmpty { try TokenStorage.shared.save(accessToken: token, refreshToken: response.refreshToken) }
                navigateToMailVerification(email: response.user?.email)
                isLoading = false
                return
            }
            
            try await handleSuccess(response: response)
            
        } catch let error as NetworkError {
            if case .serverError(let message) = error {
                let lowerMessage = message.lowercased()
                
                // Email doğrulanmamış mesajı yakala ve OTP ekranına yönlendir
                if lowerMessage.contains("verify") || lowerMessage.contains("aktivasyon") || lowerMessage.contains("doğrula") {
                    navigateToMailVerification()
                } else if lowerMessage.contains("password") || lowerMessage.contains("parola") || lowerMessage.contains("şifre") {
                    passwordError = message
                } else if lowerMessage.contains("user") || lowerMessage.contains("kullanıcı") || lowerMessage.contains("email") {
                    credentialError = message
                } else {
                    generalErrorMessage = message
                }
            } else {
                generalErrorMessage = error.localizedDescription
            }
        } catch {
            generalErrorMessage = "Beklenmedik bir hata oluştu: \(error.localizedDescription)"
        }
        
        isLoading = false
    }
    
    // MARK: - Social Login Actions (Tetikleyiciler)
    func signInWithGoogle() async {
        isLoading = true
        clearErrors()
        
        do {
            guard let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
                  let rootViewController = windowScene.windows.first?.rootViewController else {
                throw NetworkError.unknown(URLError(.cannotFindHost))
            }
            
            let result = try await GIDSignIn.sharedInstance.signIn(withPresenting: rootViewController)
            
            guard let googleIdToken = result.user.idToken?.tokenString, !googleIdToken.isEmpty else {
                throw NetworkError.serverError(message: "Google ID Token alınamadı.")
            }

            // Firebase'e sign-in yap
            let credential = GoogleAuthProvider.credential(
                withIDToken: googleIdToken,
                accessToken: result.user.accessToken.tokenString
            )
            let firebaseResult = try await Auth.auth().signIn(with: credential)

            // Firebase ID token'ını al (backend Firebase Admin SDK ile doğruluyorsa bu çalışır)
            let firebaseIdToken = try await firebaseResult.user.getIDToken(forcingRefresh: true)

            #if DEBUG
            print("DEBUG: [SOCIAL AUTH] provider=google, tokenSource=firebase")
            #endif
            await sendSocialTokenToBackend(provider: "google", idToken: firebaseIdToken)
            
        } catch {
            generalErrorMessage = "Google girişi başarısız: \(error.localizedDescription)"
            isLoading = false
        }
    }
        
    func signInWithApple() async {
        isLoading = true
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
        
        do {
            let response = try await authService.socialLogin(request: request)
            
            if let isVerified = response.emailVerified, isVerified == false {
                if let token = response.token, !token.isEmpty { try TokenStorage.shared.save(accessToken: token, refreshToken: response.refreshToken) }
                navigateToMailVerification(email: response.user?.email)
                isLoading = false
                return
            }
            
            try await handleSuccess(response: response)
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
            generalErrorMessage = "Sunucu hatası: \(error.localizedDescription)"
        }
        
        isLoading = false
    }
    
    private func handleSuccess(response: LoginResponse) async throws {
        guard let token = response.token, !token.isEmpty else {
            generalErrorMessage = response.message ?? "Giriş yanıtında oturum bilgisi bulunamadı."
            isLoggedIn = false
            return
        }

        try await FirebaseAuthSessionManager.signInIfNeeded(withCustomToken: response.firebaseToken)
        try authManager.login(token: token, refreshToken: response.refreshToken)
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
