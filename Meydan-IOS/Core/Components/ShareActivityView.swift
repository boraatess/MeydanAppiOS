import SwiftUI
import UIKit

enum ShareMessage {
    static func profile(username: String, url: URL) -> String {
        let name = username.trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "@"))
        let title = name.isEmpty ? "Bu profili görüntüle" : "@\(name) kişisinin profilini görüntüle"
        return "\(title) – Meydan App\n\(url.absoluteString)"
    }

    static func room(title: String, inviter: String = "", url: URL) -> String {
        let name = inviter.trimmingCharacters(in: .whitespacesAndNewlines)
        let invitation = name.isEmpty ? "Seni" : "\(name) seni"
        let roomTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let destination = roomTitle.isEmpty ? "bir yayına" : "“\(roomTitle)” yayınına"
        return "\(invitation) Meydan’da \(destination) davet ediyor! Meydan App’i hemen indir ve katıl.\n\(url.absoluteString)"
    }
}

/// UIActivityViewController'ı SwiftUI içinde kullanmak için wrapper.
/// Kullanım: .sheet(isPresented: $show) { ShareActivityView(items: [url]) }
struct ShareActivityView: UIViewControllerRepresentable {
    let items: [Any]
    var applicationActivities: [UIActivity]? = nil

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(
            activityItems: items,
            applicationActivities: applicationActivities
        )
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
