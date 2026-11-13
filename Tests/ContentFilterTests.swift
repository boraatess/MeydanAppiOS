import Foundation

// Run with swiftc Core/Validation/{BlockedTerms,ContentFilter}.swift and this file.
@main
struct ContentFilterTests {
    static func main() {
        let turkish = Locale(identifier: "tr_TR")
        for term in BlockedTerms.values {
            precondition(ContentFilter.warning(for: term) != nil, "Missed document entry: \(term)")
            precondition(ContentFilter.warning(for: term.uppercased(with: turkish)) != nil,
                         "Missed uppercase entry: \(term)")
            precondition(ContentFilter.warning(for: "(\(term))") != nil,
                         "Missed punctuation boundary: \(term)")
        }

        let blocked = [
            "Bu ahmak!", "a.mk", "g*t", "18+", ":poop:", "31", "30+1",
            "şerefsizin\n\t evladı", "a\u{200B}mk", "ａｍｋ", "ŞEREFSİZ",
            "akp", "user_amk", "amciklere", "şerefsizsiz"
        ]
        for text in blocked {
            precondition(ContentFilter.warning(for: text) != nil, "Expected rejection: \(text)")
        }

        let allowed = [
            "", "  \n", "Merhaba herkese!", "normal", "tamam", "kitap", "toplantı",
            "destekli", "131", "310", "şık", "ışık", "aXmk", "gXt", "Merhaba 👋",
            "takip", "destek", "durum", "müslüman", "salak", "allah", "ana", "mal", "top",
            "Bana destek olur musun?", "Sayfayı takip et", "Bugünkü durum nasıl?"
        ]
        for text in allowed {
            precondition(ContentFilter.warning(for: text) == nil, "Unexpected rejection: \(text)")
        }
        print("Passed: all \(BlockedTerms.values.count) document entries, Turkish case, Unicode, phrases and word boundaries.")
    }
}
