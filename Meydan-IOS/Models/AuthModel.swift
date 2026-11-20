import Foundation

struct RegisterRequest: Codable, Hashable {
    let fullName: String
    let username: String
    let email: String
    let password: String
    var birthday: String?
}

typealias RegisterResponse = LoginResponse

struct LoginRequest: Codable {
    let identifier: String
    let password: String
    var fcmToken: String? = nil

    enum CodingKeys: String, CodingKey {
        case identifier, password
        case fcmToken = "fcm_token"
    }
}

struct LoginResponse: Decodable {
    let status: String?
    let token: String?
    let refreshToken: String?
    let firebaseToken: String?
    let user: AuthUserMinimal?
    let message: String?
    let error: String?
    let emailVerified: Bool?

    private enum CodingKeys: String, CodingKey {
        case status
        case token
        case tokens
        case firebaseToken
        case accessToken
        case jwt
        case user
        case message
        case error
        case emailVerified
        case data
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let nested = try? container.decode(LoginResponsePayload.self, forKey: .data)

        status = (try? container.decode(String.self, forKey: .status)) ?? nested?.status
        let tokens = try? container.decode(AuthTokens.self, forKey: .tokens)
        token = tokens?.accessToken ?? (try? container.decode(String.self, forKey: .token))
            ?? (try? container.decode(String.self, forKey: .accessToken))
            ?? (try? container.decode(String.self, forKey: .jwt))
            ?? nested?.token
        refreshToken = tokens?.refreshToken ?? nested?.refreshToken
        firebaseToken = (try? container.decode(String.self, forKey: .firebaseToken))
            ?? nested?.firebaseToken
        user = (try? container.decode(AuthUserMinimal.self, forKey: .user)) ?? nested?.user
        message = (try? container.decode(String.self, forKey: .message)) ?? nested?.message
        error = try? container.decode(String.self, forKey: .error)
        emailVerified = (try? container.decode(Bool.self, forKey: .emailVerified))
            ?? nested?.emailVerified ?? user?.emailVerified
    }
}

private struct LoginResponsePayload: Decodable {
    let status: String?
    let token: String?
    let refreshToken: String?
    let firebaseToken: String?
    let user: AuthUserMinimal?
    let message: String?
    let emailVerified: Bool?

    private enum CodingKeys: String, CodingKey {
        case status
        case token
        case tokens
        case firebaseToken
        case accessToken
        case jwt
        case user
        case message
        case emailVerified
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        status = try? container.decode(String.self, forKey: .status)
        let tokens = try? container.decode(AuthTokens.self, forKey: .tokens)
        token = tokens?.accessToken ?? (try? container.decode(String.self, forKey: .token))
            ?? (try? container.decode(String.self, forKey: .accessToken))
            ?? (try? container.decode(String.self, forKey: .jwt))
        refreshToken = tokens?.refreshToken
        firebaseToken = try? container.decode(String.self, forKey: .firebaseToken)
        user = try? container.decode(AuthUserMinimal.self, forKey: .user)
        message = try? container.decode(String.self, forKey: .message)
        emailVerified = (try? container.decode(Bool.self, forKey: .emailVerified)) ?? user?.emailVerified
    }
}

private struct AuthTokens: Decodable {
    let accessToken: String?
    let refreshToken: String?
    enum CodingKeys: String, CodingKey {
        case accessToken = "access_token"
        case refreshToken = "refresh_token"
    }
}

struct AuthUserMinimal: Decodable {
    let email: String?
    let id: String
    let emailVerified: Bool?
    let isOnboarded: Bool?
    enum CodingKeys: String, CodingKey {
        case email
        case id, legacyID = "_id"
        case emailVerified = "email_verified"
        case isOnboarded = "is_onboarded"
    }
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        email = try container.decodeIfPresent(String.self, forKey: .email)
        id = try container.decodeIfPresent(String.self, forKey: .id) ?? container.decode(String.self, forKey: .legacyID)
        emailVerified = try container.decodeIfPresent(Bool.self, forKey: .emailVerified)
        isOnboarded = try container.decodeIfPresent(Bool.self, forKey: .isOnboarded)
    }
}

struct SocialLoginRequest: Codable {
    let idToken: String
    let provider: String
    var fcmToken: String? = nil
    var fullName: String? = nil

    enum CodingKeys: String, CodingKey {
        case provider, fullName
        case idToken = "id_token"
        case fcmToken = "fcm_token"
    }
}

struct ErrorResponse: Codable {
    let message: String?
    let error: String?
}

struct ErrorArrayResponse: Codable {
    let errors: [String]
}

struct ForgotPasswordRequest: Codable {
    let email: String
}

struct ResetPasswordRequest: Codable {
    let resetToken: String
    let newPassword: String
}
struct VerifyResetCodeRequest: Codable {
    let email: String
    let code: String
}

struct VerifyResetCodeResponse: Decodable {
    let status: String?
    let success: Bool?
    let message: String?
    let resetToken: String?

    private enum CodingKeys: String, CodingKey {
        case status, success, message, resetToken, reset_token, token, data
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let data = try? container.decode(VerifyResetCodePayload.self, forKey: .data)
        status = try container.decodeIfPresent(String.self, forKey: .status) ?? data?.status
        success = try container.decodeIfPresent(Bool.self, forKey: .success) ?? data?.success
        message = try container.decodeIfPresent(String.self, forKey: .message) ?? data?.message
        resetToken = try container.decodeIfPresent(String.self, forKey: .resetToken)
            ?? container.decodeIfPresent(String.self, forKey: .reset_token)
            ?? container.decodeIfPresent(String.self, forKey: .token)
            ?? data?.resetToken
    }
    
    var isSuccess: Bool {
        if let success = success { return success }
        if let status = status {
            return ["ok", "success", "verified", "confirmed"].contains(status.lowercased())
        }
        return false
    }
}

private struct VerifyResetCodePayload: Decodable {
    let status: String?
    let success: Bool?
    let message: String?
    let resetToken: String?

    private enum CodingKeys: String, CodingKey { case status, success, message, resetToken, reset_token, token }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        status = try container.decodeIfPresent(String.self, forKey: .status)
        success = try container.decodeIfPresent(Bool.self, forKey: .success)
        message = try container.decodeIfPresent(String.self, forKey: .message)
        resetToken = try container.decodeIfPresent(String.self, forKey: .resetToken)
            ?? container.decodeIfPresent(String.self, forKey: .reset_token)
            ?? container.decodeIfPresent(String.self, forKey: .token)
    }
}

struct UpdateBirthDateRequest: Codable {
    let birthday: String
}
struct UpdateProfileRequest: Encodable, Sendable {
    let username: String?
    let fullName: String?
    let bio: String?
    let avatar: String?
    let birthday: String?
}

struct ImageUploadResponse: Decodable, Sendable {
    let status: String?
    let message: String?
    let url: String?
    let imageUrl: String?
    let avatar: String?
    let data: ImageUploadData?

    var uploadedURL: String? {
        url ?? imageUrl ?? avatar ?? data?.url ?? data?.imageUrl ?? data?.avatar
    }
}

struct ImageUploadData: Decodable, Sendable {
    let url: String?
    let imageUrl: String?
    let avatar: String?
}

struct DisableAccountRequest: Encodable, Sendable {
    let ticket: String?
}

struct RequestEmailUpdateRequest: Encodable, Sendable {
    let newEmail: String
}

struct VerifyEmailUpdateRequest: Encodable, Sendable {
    let code: String
    let newEmail: String
}

struct SupportRequest: Encodable, Sendable {
    let subject: String
    let message: String
    let images: [String]
}
