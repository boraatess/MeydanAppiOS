import Combine
import Foundation
import Network

@MainActor
final class ConnectivityMonitor: ObservableObject {
    @Published private(set) var status: ConnectivityStatus = .checking

    private let pathMonitor = NWPathMonitor()
    private let queue = DispatchQueue(label: "com.meydan.connectivity")
    private var state = ConnectivityState()
    private var isActive = false
    private var pollingTask: Task<Void, Never>?
    private var generation = 0
    private let session: URLSession

    init() {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 8
        configuration.timeoutIntervalForResource = 10
        configuration.waitsForConnectivity = false
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.urlCache = nil
        configuration.httpCookieStorage = nil
        session = URLSession(configuration: configuration)

        guard !RuntimeEnvironment.isSwiftUIPreview else { return }
        pathMonitor.pathUpdateHandler = { [weak self] path in
            let available = path.status == .satisfied
            Task { @MainActor [weak self] in
                self?.pathChanged(isAvailable: available)
            }
        }
        pathMonitor.start(queue: queue)
    }

    func setActive(_ active: Bool) {
        guard active != isActive else { return }
        isActive = active
        restartPolling()
    }

    private func pathChanged(isAvailable: Bool) {
        state.updatePath(isAvailable: isAvailable)
        status = state.status
        restartPolling()
    }

    private func restartPolling() {
        generation += 1
        pollingTask?.cancel()
        pollingTask = nil
        guard isActive, state.hasNetworkPath else { return }
        let currentGeneration = generation
        pollingTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                await self.probe(generation: currentGeneration)
                // Quickly confirm failures; avoid showing a warning for a single timeout.
                let delay: UInt64 = self.status == .connected && self.state.consecutiveFailures == 0 ? 30 : 5
                do {
                    try await Task.sleep(nanoseconds: delay * 1_000_000_000)
                } catch { return }
            }
        }
    }

    private func probe(generation: Int) async {
        guard let url = URL(string: AppConfig.apiBaseURL) else { return }
        var request = URLRequest(url: url)
        request.httpMethod = "HEAD"
        request.cachePolicy = .reloadIgnoringLocalCacheData
        let receivedResponse: Bool
        do {
            let (_, response) = try await session.data(for: request)
            // Even 401/404/500 proves connectivity. Server failures aren't offline status.
            receivedResponse = response is HTTPURLResponse
        } catch {
            receivedResponse = false
        }
        guard !Task.isCancelled, self.generation == generation, isActive else { return }
        let previousStatus = status
        state.recordProbe(didReceiveResponse: receivedResponse)
        status = state.status
        if status == .connected, previousStatus != .connected {
            NotificationCenter.default.post(name: .retryFailedImages, object: nil)
        }
    }

    deinit {
        pollingTask?.cancel()
        pathMonitor.cancel()
        session.invalidateAndCancel()
    }
}
