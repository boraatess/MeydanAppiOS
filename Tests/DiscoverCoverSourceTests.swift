import Foundation

@main
struct DiscoverCoverSourceTests {
    static func main() {
        let assets: (String) -> Bool = { $0 == "onboarding1" }
        assert(DiscoverCoverSource.resolve("", assetExists: assets) == .placeholder)
        assert(DiscoverCoverSource.resolve(" \n", assetExists: assets) == .placeholder)
        assert(DiscoverCoverSource.resolve("sample_match_1", assetExists: assets) == .placeholder)
        assert(DiscoverCoverSource.resolve(" onboarding1 ", assetExists: assets) == .asset("onboarding1"))
        assert(DiscoverCoverSource.resolve("/uploads/missing.jpg", assetExists: assets) == .placeholder)
        assert(DiscoverCoverSource.resolve("https://", assetExists: assets) == .placeholder)
        assert(DiscoverCoverSource.resolve("file:///tmp/photo.jpg", assetExists: assets) == .placeholder)
        let source = " https://example.com/cover.jpg?token=abc%2Fdef\n"
        assert(DiscoverCoverSource.resolve(source, assetExists: assets) == .remote(URL(string: source.trimmingCharacters(in: .whitespacesAndNewlines))!))
        if case .remote = DiscoverCoverSource.resolve("HTTPS://example.com/cover.jpg", assetExists: assets) {} else {
            fatalError("Uppercase URL scheme must be recognized")
        }
        print("Discover cover source tests passed (9 cases)")
    }
}
