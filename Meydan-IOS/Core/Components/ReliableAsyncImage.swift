import SwiftUI
import UIKit
import ImageIO

extension Notification.Name {
    static let retryFailedImages = Notification.Name("retryFailedImages")
}

/// Successful decoded images are shared across cards, profiles and search results.
/// Failed responses are never cached. Signed URL query parameters remain unchanged.
@MainActor
final class RemoteImageLoader {
    static let shared = RemoteImageLoader()

    private let cache = NSCache<NSURL, UIImage>()
    private var inFlight: [URL: Task<UIImage, Error>] = [:]
    private let session: URLSession

    init(session: URLSession? = nil) {
        if let session {
            self.session = session
        } else {
            let configuration = URLSessionConfiguration.default
            configuration.httpMaximumConnectionsPerHost = 6
            configuration.timeoutIntervalForRequest = 25
            configuration.timeoutIntervalForResource = 60
            self.session = URLSession(configuration: configuration)
        }
        cache.totalCostLimit = 64 * 1024 * 1024
        cache.countLimit = 200
    }

    func image(for url: URL) async throws -> UIImage {
        guard ["https", "http"].contains(url.scheme?.lowercased() ?? ""),
              url.host?.isEmpty == false else { throw URLError(.badURL) }
        if let image = cache.object(forKey: url as NSURL) { return image }
        if let task = inFlight[url] { return try await task.value }

        let task = Task<UIImage, Error> {
            for attempt in 0..<3 {
                do {
                    // A previously cached error page must not prevent a fresh download.
                    let request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData)
                    let (data, response) = try await session.data(for: request)
                    guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
                    guard (200..<300).contains(http.statusCode) else {
                        throw ImageDownloadError.http(http.statusCode)
                    }
                    guard let image = Self.decode(data) else { throw ImageDownloadError.invalidImage }
                    cache.setObject(image, forKey: url as NSURL,
                                    cost: (image.cgImage?.bytesPerRow ?? 0) * (image.cgImage?.height ?? 0))
                    return image
                } catch {
                    guard attempt < 2, Self.shouldRetry(error) else { throw error }
                    try await Task.sleep(for: .seconds(attempt + 1))
                }
            }
            throw URLError(.cannotLoadFromNetwork)
        }
        inFlight[url] = task
        defer { inFlight[url] = nil }
        return try await task.value
    }

    private static func decode(_ data: Data) -> UIImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: 1600,
                kCGImageSourceShouldCacheImmediately: true
              ] as CFDictionary) else { return nil }
        return UIImage(cgImage: image)
    }

    private static func shouldRetry(_ error: Error) -> Bool {
        if let error = error as? ImageDownloadError {
            switch error {
            case .http(let status): return status == 408 || status == 429 || status >= 500
            case .invalidImage: return true
            }
        }
        if let error = error as? URLError {
            return [.timedOut, .networkConnectionLost, .notConnectedToInternet,
                    .cannotConnectToHost, .cannotFindHost, .dnsLookupFailed].contains(error.code)
        }
        return false
    }
}

private enum ImageDownloadError: Error {
    case http(Int)
    case invalidImage
}

/// Matches the existing AsyncImage call sites while adding shared caching and retries.
struct ReliableAsyncImage<Content: View>: View {
    let url: URL?
    let content: (AsyncImagePhase) -> Content
    @State private var phase: AsyncImagePhase = .empty
    @State private var retryID = UUID()

    init(url: URL?, @ViewBuilder content: @escaping (AsyncImagePhase) -> Content) {
        self.url = url
        self.content = content
    }

    var body: some View {
        content(phase)
            .task(id: LoadID(url: url, retryID: retryID)) {
                phase = .empty
                guard let url else { return }
                do {
                    let image = try await RemoteImageLoader.shared.image(for: url)
                    try Task.checkCancellation()
                    phase = .success(Image(uiImage: image))
                } catch {
                    guard !Task.isCancelled else { return }
                    phase = .failure(error)
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: .retryFailedImages)) { _ in
                retryIfFailed()
            }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
                retryIfFailed()
            }
    }

    private func retryIfFailed() {
        if case .failure = phase { retryID = UUID() }
    }

    private struct LoadID: Equatable {
        let url: URL?
        let retryID: UUID
    }
}

extension ReliableAsyncImage {
    init<I: View, P: View>(url: URL?, @ViewBuilder content: @escaping (Image) -> I,
                          @ViewBuilder placeholder: @escaping () -> P) where Content == _ConditionalContent<I, P> {
        self.init(url: url) { phase in
            if case .success(let image) = phase {
                content(image)
            } else {
                placeholder()
            }
        }
    }
}
