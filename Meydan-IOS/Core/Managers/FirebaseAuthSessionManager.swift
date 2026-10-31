import Foundation
import FirebaseAuth
import FirebaseCore

@MainActor
enum FirebaseAuthSessionManager {
    static func signInIfNeeded(withCustomToken customToken: String?, preserveExistingSession: Bool = false) async throws {
        guard let customToken = customToken?.trimmingCharacters(in: .whitespacesAndNewlines),
              !customToken.isEmpty else {
            if !preserveExistingSession, FirebaseApp.app() != nil {
                try Auth.auth().signOut()
            }
            print("DEBUG: Firebase custom token response içinde yok veya boş.")
            return
        }

        let result = try await Auth.auth().signIn(withCustomToken: customToken)
        print("DEBUG: Firebase Auth custom token ile giriş başarılı. uid: \(result.user.uid)")
    }
    static func validateChatSession() async throws {
        guard FirebaseApp.app() != nil, let user = Auth.auth().currentUser, !user.isAnonymous else {
            throw NetworkError.serverError(message: "Sohbet için Firebase oturumu bulunamadı. Lütfen yeniden giriş yapın.")
        }
        // The Firebase SDK refreshes its own ID token when necessary, independently of API tokens.
        _ = try await user.getIDToken()
        guard Auth.auth().currentUser?.uid == user.uid else {
            throw NetworkError.serverError(message: "Sohbet oturumu değişti. Lütfen tekrar deneyin.")
        }
    }
}
