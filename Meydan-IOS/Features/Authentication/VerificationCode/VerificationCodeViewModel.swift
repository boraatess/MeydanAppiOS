import Foundation
import Combine

extension Notification.Name {
    static let emailVerificationCompleted = Notification.Name("meydan.emailVerificationCompleted")
}

@MainActor
class VerificationCodeViewModel: ObservableObject {
    enum Mode: Equatable {
        case resetPassword
        case activateAccount
        case emailUpdate
    }
    
    @Published var isLoading: Bool = false
    @Published var errorMessage: String?
    @Published var resendSuccessMessage: String?
    private let authFlowState: AuthenticationFlowState
    private let authService: AuthServiceProtocol
    
    @Published var timeRemaining: Int = 300
    @Published var progress: Double = 1.0
    private var timer: AnyCancellable?
    private var expirationDate: Date?
    private let totalTime: Int = 300
    
    // Girilen doğrulama kodu
    @Published var code: String = ""
    @Published var verificationSucceeded: Bool = false
    @Published var timerExpired: Bool = false
    
    let email: String
    let userId: String?
    let password: String? // Added for emailUpdate
    let mode: Mode

    var isCodeLengthValid: Bool {
        code.count == 4
    }
    
    init(email: String, userId: String? = nil, password: String? = nil, mode: Mode = .activateAccount, authFlowState: AuthenticationFlowState, authService: AuthServiceProtocol = AuthService()) {
        self.email = email
        self.userId = userId
        self.password = password
        self.mode = mode
        self.authFlowState = authFlowState
        self.authService = authService
        startTimer()
    }

    func checkVerificationStatus() async {
        guard !isLoading, !verificationSucceeded, !timerExpired else { return }
        isLoading = true
        errorMessage = nil

        guard isCodeLengthValid else {
            isLoading = false
            errorMessage = mode == .resetPassword
                ? "Lütfen e-postadaki 4 haneli kodu eksiksiz giriniz."
                : "Lütfen e-postadaki 4 haneli kodu eksiksiz giriniz."
            return
        }

        do {
            switch mode {
            case .resetPassword:
                // Kod doğrulanır ve geçici resetToken alınır, sonra ResetPassword ekranına geçilir
                let request = VerifyResetCodeRequest(email: email, code: code)
                let response = try await authService.verifyResetCode(request: request)
                self.isLoading = false
                if response.isSuccess, let token = response.resetToken, !token.isEmpty {
                    self.authFlowState.navigate(to: .resetPassword(email: self.email, token: token))
                } else {
                    self.errorMessage = response.message ?? "Kod hatalı veya süresi dolmuş."
                }
            case .activateAccount:
                guard !email.isEmpty, let numericCode = Int(code) else {
                    isLoading = false
                    errorMessage = "Kullanıcı bilgisi eksik. Lütfen tekrar deneyin."
                    return
                }
                let request = ConfirmMailRequest(email: email, code: numericCode)
                let response = try await authService.confirmMail(request: request)
                self.isLoading = false
                if response.isSuccess {
                    self.verificationSucceeded = true
                    self.authFlowState.navigate(to: .activationSuccess(email: self.email))
                    NotificationCenter.default.post(name: .emailVerificationCompleted, object: nil)
                } else {
                    self.errorMessage = response.message
                }
            case .emailUpdate:
                let request = VerifyEmailUpdateRequest(code: code, newEmail: email)
                _ = try await authService.verifyEmailUpdate(request: request)
                self.isLoading = false
                self.verificationSucceeded = true
            }
        } catch let error as NetworkError {
            self.isLoading = false
            self.errorMessage = error.localizedDescription
        } catch {
            self.isLoading = false
            self.errorMessage = "Beklenmedik bir hata oluştu."
        }
    }
    
    var canResend: Bool { timerExpired && !isLoading && !verificationSucceeded }

    func resendLink() {
        guard canResend else { return }
        Task {
            await sendOTP(resetTimer: true, successFallback: "Kod gönderme isteğiniz alındı. Gelen kutunuzu ve spam klasörünü kontrol edin.")
        }
    }

    private func sendOTP(resetTimer: Bool, successFallback: String) async {
        guard !isLoading else { return }
        guard !email.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            errorMessage = "E-posta adresi bulunamadı. Lütfen tekrar giriş yapın."
            return
        }
        isLoading = true
        errorMessage = nil
        resendSuccessMessage = nil
        do {
            switch mode {
            case .resetPassword:
                let request = ForgotPasswordRequest(email: email)
                _ = try await authService.forgotPassword(request: request)
                resendSuccessMessage = successFallback
            case .activateAccount:
                let request = ResendConfirmMailRequest(email: email)
                let response = try await authService.resendConfirmMail(request: request)
                guard response.isSuccess else {
                    throw NetworkError.serverError(message: response.message ?? "Doğrulama kodu yeniden gönderilemedi.")
                }
                resendSuccessMessage = response.message ?? successFallback
            case .emailUpdate:
                let request = RequestEmailUpdateRequest(newEmail: email)
                _ = try await authService.requestEmailUpdate(request: request)
            }

            if resetTimer {
                code = ""
                timerExpired = false
                timeRemaining = totalTime
                progress = 1.0
                startTimer()
            }
        } catch let error as NetworkError {
            errorMessage = error.localizedDescription
        } catch {
            errorMessage = "Beklenmedik bir hata oluştu."
        }
        isLoading = false
    }
    
    private func startTimer() {
        timer?.cancel()
        expirationDate = Date().addingTimeInterval(TimeInterval(timeRemaining))

        timer = Timer.publish(every: 1, on: .main, in: .common)
            .autoconnect()
            .sink { [weak self] _ in
                guard let self = self else { return }

                let remaining = max(0, Int(ceil((self.expirationDate ?? .now).timeIntervalSinceNow)))
                self.timeRemaining = remaining
                self.progress = Double(remaining) / Double(self.totalTime)
                if remaining == 0 {
                    self.timer?.cancel()
                    self.timerExpired = true
                }
            }
    }
}
