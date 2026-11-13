
import Foundation
import SwiftUI

@MainActor
class DeleteAccountViewModel: ObservableObject {
    @Published var password = ""
    @Published var isLoading = false
    @Published var errorMessage: String?
    @Published var step: Int = 1
    
    private let authService: AuthServiceProtocol
    
    init(authService: AuthServiceProtocol = AuthService()) {
        self.authService = authService
    }
    
    func deleteAccount(isSocialLogin: Bool = false) async -> Bool {
        guard !isLoading else { return false }
        guard isSocialLogin || !password.isEmpty else {
            errorMessage = "Lütfen şifrenizi giriniz."
            return false
        }
        
        isLoading = true
        errorMessage = nil
        
        do {
            var ticket: String?
            if !isSocialLogin {
                let checkResponse = try await authService.checkPassword(request: CheckPasswordRequest(password: password))
                guard checkResponse.isValid, let verifiedTicket = checkResponse.ticket, !verifiedTicket.isEmpty else {
                    isLoading = false
                    errorMessage = "Şifre hatalı. Lütfen tekrar deneyiniz."
                    return false
                }
                ticket = verifiedTicket
            }
            _ = try await authService.deleteAccount(ticket: ticket)
            isLoading = false
            step = 3
            return true
        } catch {
            isLoading = false
            errorMessage = error.localizedDescription
            return false
        }
    }
    
    func goToStep2() {
        step = 2
    }
    
    func reset() {
        step = 1
        password = ""
        errorMessage = nil
    }
}
