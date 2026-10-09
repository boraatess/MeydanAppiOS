import Foundation
import SwiftUI

@MainActor
class PasswordRenewalViewModel: ObservableObject {
    
    @Published var currentPassword = ""
    @Published var newPassword = ""
    @Published var confirmPassword = ""
    @Published var isLoading = false
    @Published var errorMessage: String?
    private var ticket: String?
    @Published var step: Int = 1

    @Published var hasMinLength = false
    @Published var hasUpperLowerCase = false
    @Published var hasNumber = false
    
    func checkCurrentPassword() async -> Bool {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        
        ticket = nil
        do {
            let request = CheckPasswordRequest(password: currentPassword)
            let response = try await AuthService.shared.checkPassword(request: request)
            if response.isValid, let ticket = response.ticket, !ticket.isEmpty {
                self.ticket = ticket
                step = 2
                return true
            } else {
                errorMessage = "Parola yanlış."
                return false
            }
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    func updateValidation() {
        hasMinLength = newPassword.count >= 8
        let hasUpper = newPassword.range(of: "[A-Z]", options: .regularExpression) != nil
        let hasLower = newPassword.range(of: "[a-z]", options: .regularExpression) != nil
        hasUpperLowerCase = hasUpper && hasLower
        hasNumber = newPassword.range(of: "[0-9]", options: .regularExpression) != nil
    }

    var isNewPasswordValid: Bool {
        hasMinLength && hasUpperLowerCase && hasNumber
    }
    
    func updatePassword() async -> Bool {
        guard !newPassword.isEmpty else {
            errorMessage = "Lutfen yeni bir parola girin."
            return false
        }

        guard isNewPasswordValid else {
            errorMessage = "Sifreniz, 1 buyuk karakter, 1 kucuk karakter ve rakam icermelidir."
            return false
        }

        guard newPassword == confirmPassword else {
            errorMessage = "Parolalar eslesmiyor."
            return false
        }
        
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        
        do {
            guard let ticket, !ticket.isEmpty else {
                errorMessage = "Lütfen mevcut parolanızı tekrar doğrulayın."
                step = 1
                return false
            }
            let request = SetPasswordRequest(ticket: ticket, newPass: newPassword, confirmPassword: confirmPassword)
            _ = try await AuthService.shared.setPassword(request: request)
            self.ticket = nil
            return true
        } catch {
            self.ticket = nil
            step = 1
            errorMessage = error.localizedDescription
            return false
        }
    }
}

struct SetPasswordRequest: Encodable, Sendable {
    let ticket: String
    let newPass: String
    let confirmPassword: String
    enum CodingKeys: String, CodingKey {
        case ticket
        case newPass = "new_password"
        case confirmPassword = "confirm_password"
    }
}

struct CheckPasswordRequest: Encodable, Sendable {
    let password: String
}

struct CheckPasswordResponse: Decodable, Sendable {
    let ticket: String?
    let message: String?
    let success: Bool?
    var isValid: Bool { success != false && !(ticket?.isEmpty ?? true) }

    private enum CodingKeys: String, CodingKey { case ticket, accessPermitToken, message, success, data }
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let nested = try? container.nestedContainer(keyedBy: CodingKeys.self, forKey: .data)
        ticket = try container.decodeIfPresent(String.self, forKey: .ticket)
            ?? container.decodeIfPresent(String.self, forKey: .accessPermitToken)
            ?? nested?.decodeIfPresent(String.self, forKey: .ticket)
        message = try container.decodeIfPresent(String.self, forKey: .message)
        success = try container.decodeIfPresent(Bool.self, forKey: .success)
    }
}
