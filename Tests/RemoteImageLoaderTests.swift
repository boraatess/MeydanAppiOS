import Foundation
import UIKit

private final class ResponseStore: @unchecked Sendable {
    private let lock = NSLock()
    private var statuses: [Int] = []
    private var data = Data()
    private var count = 0

    func reset(statuses: [Int], data: Data) {
        lock.lock()
        defer { lock.unlock() }
        self.statuses = statuses
        self.data = data
        count = 0
    }

    func next() -> (Int, Data) {
        lock.lock()
        defer { lock.unlock() }
        let status = statuses[min(count, statuses.count - 1)]
        count += 1
        return (status, data)
    }

    var requestCount: Int {
        lock.lock()
        defer { lock.unlock() }
        return count
    }
}

private final class ImageProtocol: URLProtocol, @unchecked Sendable {
    static let store = ResponseStore()
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        let (status, data) = Self.store.next()
        let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: data)
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}

@main
struct RemoteImageLoaderTests {
    @MainActor
    static func main() async throws {
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 10, height: 10))
        let png = renderer.pngData { context in
            UIColor.red.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 10, height: 10))
        }
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [ImageProtocol.self]
        let loader = RemoteImageLoader(session: URLSession(configuration: configuration))
        let url = URL(string: "https://images.example.test/shared.png?token=keep%2Funchanged")!
        ImageProtocol.store.reset(statuses: [200], data: png)
        async let first = loader.image(for: url)
        async let second = loader.image(for: url)
        let (a, b) = try await (first, second)
        precondition(a === b && ImageProtocol.store.requestCount == 1)
        _ = try await loader.image(for: url)
        precondition(ImageProtocol.store.requestCount == 1, "Successful image must be cached")

        ImageProtocol.store.reset(statuses: [503, 200], data: png)
        _ = try await loader.image(for: URL(string: "https://images.example.test/retry.png")!)
        precondition(ImageProtocol.store.requestCount == 2)

        let missing = URL(string: "https://images.example.test/missing.png")!
        ImageProtocol.store.reset(statuses: [404], data: png)
        do {
            _ = try await loader.image(for: missing)
            preconditionFailure("404 must fail even if its body contains an image")
        } catch {}
        precondition(ImageProtocol.store.requestCount == 1, "404 must not be retried automatically")
        ImageProtocol.store.reset(statuses: [200], data: png)
        _ = try await loader.image(for: missing)
        precondition(ImageProtocol.store.requestCount == 1, "Failed response must not be cached")

        let broken = URL(string: "https://images.example.test/broken.png")!
        ImageProtocol.store.reset(statuses: [200], data: Data("not an image".utf8))
        do {
            _ = try await loader.image(for: broken)
            preconditionFailure("Invalid image must fail")
        } catch {}
        precondition(ImageProtocol.store.requestCount == 3)
        ImageProtocol.store.reset(statuses: [200], data: png)
        _ = try await loader.image(for: broken)
        print("Remote image cache, shared requests, retries and invalid response tests passed")
    }
}
