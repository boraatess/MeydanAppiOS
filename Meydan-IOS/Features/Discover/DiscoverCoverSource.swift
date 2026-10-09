import Foundation

enum DiscoverCoverSource: Equatable {
    case remote(URL)
    case asset(String)
    case placeholder

    static func resolve(_ source: String, assetExists: (String) -> Bool) -> Self {
        let value = source.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return .placeholder }
        if let url = URL(string: value),
           let scheme = url.scheme?.lowercased(), ["https", "http"].contains(scheme),
           let host = url.host, !host.isEmpty {
            return .remote(url)
        }
        return assetExists(value) ? .asset(value) : .placeholder
    }
}
