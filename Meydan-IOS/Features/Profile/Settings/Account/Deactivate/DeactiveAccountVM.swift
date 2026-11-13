//
//  DeactiveAccountVM.swift
//  Meydan-IOS
//
//  Created by bora ateş on 24.04.2026.
//

import Foundation

@MainActor
class DeactiveAccountVM: ObservableObject {
    
    @Published var password = ""
    @Published var isLoading = false
    @Published var errorMessage: String?
    @Published var isDeactivated = false
    
    func deactivateAccount(isSocialLogin: Bool = false) async -> Bool {
        guard !isLoading else { return false }
        guard isSocialLogin || !password.isEmpty else {
            errorMessage = "Lütfen şifrenizi giriniz."
            return false
        }
        
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        
        do {
            var ticket: String?
            if !isSocialLogin {
                let check = try await UserService.shared.checkPassword(request: CheckPasswordRequest(password: password))
                guard check.isValid, let verifiedTicket = check.ticket, !verifiedTicket.isEmpty else {
                    errorMessage = "Parolanız doğrulanamadı."
                    return false
                }
                ticket = verifiedTicket
            }
            let request = DisableAccountRequest(ticket: ticket)
            _ = try await UserService.shared.disableAccount(request: request)
            isDeactivated = true
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
        
    }
    
    
}
