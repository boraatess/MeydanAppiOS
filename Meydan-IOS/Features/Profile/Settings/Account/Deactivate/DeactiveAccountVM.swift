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
    
    func deactivateAccount() async -> Bool {
        guard !password.isEmpty else {
            errorMessage = "Lütfen şifrenizi giriniz."
            return false
        }
        
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        
        do {
            let check = try await UserService.shared.checkPassword(request: CheckPasswordRequest(password: password))
            guard check.isValid, let ticket = check.ticket, !ticket.isEmpty else {
                errorMessage = "Parolanız doğrulanamadı."
                return false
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
