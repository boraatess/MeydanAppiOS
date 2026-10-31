import Foundation

enum NetworkError: Error, LocalizedError {
    case invalidURL
    case decodingFailed(Error)
    case serverError(message: String)
    case unknown(Error)
    
    // Kullanıcıya gösterilecek hata mesajları
    var errorDescription: String? {
        switch self {
        case .invalidURL:
            return "Geçersiz API adresi."
        case .decodingFailed:
            return "Sunucudan gelen veri işlenemedi."
        case .serverError(let message):
            if let data = message.data(using: .utf8),
               (try? JSONSerialization.jsonObject(with: data)) != nil {
                return "Gönderdiğiniz bilgiler doğrulanamadı. Lütfen alanları kontrol edip tekrar deneyin."
            }
            return message
        case .unknown:
            return "Bilinmeyen bir hata oluştu."
        }
    }
}
