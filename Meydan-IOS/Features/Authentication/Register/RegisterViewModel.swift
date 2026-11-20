import Foundation
import AuthenticationServices
@preconcurrency import GoogleSignIn
import FirebaseAuth
import UIKit

@MainActor
class RegisterViewModel: ObservableObject {
    
    @Published var fullName: String = ""
    @Published var username: String = ""
    @Published var email: String = ""
    @Published var password: String = ""
    @Published var confirmPassword: String = ""
    @Published var isAgreementAccepted: Bool = false
    
    // Her alan için özel hata mesajları
    @Published var fullNameError: String?
    @Published var usernameError: String?
    @Published var emailError: String?
    @Published var passwordError: String?
    @Published var confirmPasswordError: String?
    @Published var agreementError: String?
    
    @Published var generalErrorMessage: String?
    
    // State Properties
    @Published var isLoading = false
    @Published var loadingMessage = "Kayıt yapılıyor…"
    @Published var isRegistered = false
    
    // Dependencies
    private var authManager: AuthenticationManager
    private let authService: AuthServiceProtocol
    private var appleSignInCoordinator: AppleSignInCoordinator?
    private let authFlowState: AuthenticationFlowState
    private let appFlowState: AppFlowState
    
    init(authService: AuthServiceProtocol, authManager: AuthenticationManager, authFlowState: AuthenticationFlowState, appFlowState: AppFlowState) {
        self.authService = authService
        self.authManager = authManager
        self.authFlowState = authFlowState
        self.appFlowState = appFlowState
    }
    
    private func validatePassword() -> Bool {
        let passwordRegex = "(?=.*[A-Z])(?=.*[a-z])(?=.*[0-9]).{6,}"
        let passwordPredicate = NSPredicate(format: "SELF MATCHES %@", passwordRegex)
        return passwordPredicate.evaluate(with: password)
    }
    
    private func validateEmail() -> Bool {
        CredentialValidation.emailError(email) == nil
    }
    
    private func clearErrors() {
        fullNameError = nil
        usernameError = nil
        emailError = nil
        passwordError = nil
        confirmPasswordError = nil
        agreementError = nil
        generalErrorMessage = nil
    }
    
    func register() {
        clearErrors()
        var hasClientError = false
        
        if fullName.isEmpty {
            fullNameError = "Ad Soyad boş bırakılamaz."
            hasClientError = true
        }
        
        if CredentialValidation.containsEmoji(username) {
            usernameError = "Kullanıcı adı emoji içeremez."
            hasClientError = true
        } else if username.isEmpty {
            usernameError = "Kullanıcı Adı boş bırakılamaz."
            hasClientError = true
        }
        
        if email.isEmpty {
            emailError = "E-Posta boş bırakılamaz."
            hasClientError = true
        } else if !validateEmail() {
            emailError = "Lütfen geçerli bir e-posta adresi girin."
            hasClientError = true
        }
        
        if let error = CredentialValidation.passwordError(password) {
            passwordError = error
            hasClientError = true
        } else if !validatePassword() {
            passwordError = "Şifreniz, 1 büyük karakter, 1 küçük karakter ve rakam içermelidir."
            hasClientError = true
        }
        
        if confirmPassword.isEmpty {
            confirmPasswordError = "Parola tekrarı boş bırakılamaz."
            hasClientError = true
        } else if password != confirmPassword {
            confirmPasswordError = "Şifreler uyuşmuyor."
            hasClientError = true
        }

        if !isAgreementAccepted {
            agreementError = "Kayıt olmak için kullanıcı sözleşmesini onaylamalısınız."
            hasClientError = true
        }
        
        if let warning = ContentFilter.warning(for: fullName) {
            fullNameError = warning
            hasClientError = true
        }
        if let warning = ContentFilter.warning(for: username) {
            usernameError = warning
            hasClientError = true
        }
        if hasClientError { return }
        
        let request = RegisterRequest(
            fullName: fullName,
            username: username,
            email: email,
            password: password,
            birthday: nil
        )
        
        authFlowState.navigate(to: .birthday(request))
        
    }
    
    // MARK: - Social Login Actions (Tetikleyiciler)
    func signInWithGoogle() async {
        guard !isLoading else { return }
        isLoading = true
        loadingMessage = "Google ile devam ediliyor…"
        clearErrors()
        
        do {
            guard let rootViewController = AuthPresentation.topViewController() else {
                throw NetworkError.unknown(URLError(.cannotFindHost))
            }
            
            let result = try await GIDSignIn.sharedInstance.signIn(withPresenting: rootViewController)
            
            guard let googleIdToken = result.user.idToken?.tokenString, !googleIdToken.isEmpty else {
                throw NetworkError.serverError(message: "Google ID Token alınamadı.")
            }
            email = result.user.profile?.email ?? email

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
                generalErrorMessage = "Google ile devam edilemedi. Lütfen tekrar deneyin."
            }
            isLoading = false
        }
    }
    
    func signInWithApple() async {
        guard !isLoading else { return }
        isLoading = true
        loadingMessage = "Apple ile devam ediliyor…"
        generalErrorMessage = nil
        appleSignInCoordinator = AppleSignInCoordinator()
        
        do {
            let appleResult = try await appleSignInCoordinator?.signIn()
            
            guard let token = appleResult?.token else {
                throw NetworkError.serverError(message: "Apple ID Token alınamadı.")
            }
            
            await sendSocialTokenToBackend(provider: "apple", idToken: token, fullName: appleResult?.fullName)
            
        } catch {
            generalErrorMessage = "Apple girişi başarısız: \(error.localizedDescription)"
            isLoading = false
        }
    }
    
    func handleAppleSignIn(result: Result<ASAuthorization, Error>) async {
        isLoading = true
        generalErrorMessage = nil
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
            if let authError = error as? ASAuthorizationError, authError.code == .canceled {
                // Kullanıcı iptal etti, UI'da hata gösterme
            } else {
                print("Apple sign-in failed: \(error.localizedDescription)")
            }
            isLoading = false
        }
    }
    
    private func sendSocialTokenToBackend(provider: String, idToken: String, fullName: String? = nil) async {
        let backendProvider = provider.trimmingCharacters(in: .whitespacesAndNewlines)
        
        let request = SocialLoginRequest(idToken: idToken, provider: backendProvider, fullName: fullName)
        do {
            let response = try await authService.socialLogin(request: request)
            if response.emailVerified == false {
                let verifiedEmail = response.user?.email?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                if !verifiedEmail.isEmpty {
                    authFlowState.navigate(to: .activationOTP(email: verifiedEmail))
                } else {
                    generalErrorMessage = "E-posta doğrulaması gerekiyor. Lütfen e-posta adresinizle giriş yapın."
                }
                isLoading = false
                return
            }
            if let token = response.token {
                try await FirebaseAuthSessionManager.signInIfNeeded(withCustomToken: response.firebaseToken, preserveExistingSession: provider == "google")
                try authManager.login(token: token, refreshToken: response.refreshToken)
                appFlowState.navigate(to: .main)
                isLoading = false
            } else {
                generalErrorMessage = "Sosyal giriş başarısız. Lütfen tekrar deneyin."
            }
        } catch let error as NetworkError {
            let lower = error.localizedDescription.lowercased()
            if lower.contains("verify") || lower.contains("aktivasyon") || lower.contains("doğrula") {
                let verifiedEmail = email.trimmingCharacters(in: .whitespacesAndNewlines)
                if verifiedEmail.isEmpty {
                    generalErrorMessage = "Hesabınız doğrulanamadı. Lütfen tekrar deneyin."
                } else {
                    authFlowState.navigate(to: .activationOTP(email: verifiedEmail))
                }
            } else if lower.contains("token") || lower.contains("firebase") || lower.contains("apple") || lower.contains("google") || lower.contains("401") {
                generalErrorMessage = "Sosyal giriş başarısız. Lütfen tekrar deneyin."
            } else {
                generalErrorMessage = "Bir şeyler ters gitti. Lütfen tekrar deneyin."
            }
        } catch {
            generalErrorMessage = "Giriş sırasında bir sorun oluştu. Lütfen tekrar deneyin."
        }
        isLoading = false
    }
}
