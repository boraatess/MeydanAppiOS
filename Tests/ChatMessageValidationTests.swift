import Foundation

@main
struct ChatMessageValidationTests {
    static func main() {
        precondition(ChatMessageValidation.lengthWarning(for: "") == nil)
        precondition(ChatMessageValidation.lengthWarning(for: String(repeating: "a", count: 499)) == nil)
        precondition(ChatMessageValidation.lengthWarning(for: String(repeating: "a", count: 500)) == nil)
        precondition(ChatMessageValidation.lengthWarning(for: String(repeating: "a", count: 501)) != nil)
        let pasted = String(repeating: "Uzun mesaj\n", count: 100)
        precondition(ChatMessageValidation.lengthWarning(for: pasted) != nil)
        precondition(ChatMessageValidation.lengthWarning(for: String(pasted.prefix(500))) == nil)
        // Count visible characters, including composed emoji and Turkish letters.
        precondition(ChatMessageValidation.lengthWarning(for: String(repeating: "👨‍👩‍👧‍👦", count: 500)) == nil)
        precondition(ChatMessageValidation.lengthWarning(for: String(repeating: "ş", count: 501)) != nil)
        // Leading/trailing spaces must not silently allow an overlong draft.
        precondition(ChatMessageValidation.lengthWarning(for: " " + String(repeating: "a", count: 500)) != nil)
        print("Chat message length boundary, paste, edit and Unicode tests passed")
    }
}
