import Foundation

enum ChatMessageValidation {
    static let characterLimit = 500

    static func lengthWarning(for text: String) -> String? {
        guard text.count > characterLimit else { return nil }
        return "Mesaj en fazla \(characterLimit) karakter olabilir. Göndermek için mesajınızı kısaltın."
    }
}
