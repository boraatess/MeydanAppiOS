"""Run the production refresh coordinator with in-memory credentials and fake HTTP.
No network calls or real Keychain access. macOS swiftc required.
"""
import pathlib, subprocess, tempfile
root = pathlib.Path(__file__).resolve().parents[1]
source = (root / 'Meydan-IOS/Core/Network/APIClient.swift').read_text()
coordinator = source[source.index('@MainActor\nfinal class SessionRefreshCoordinator'):]
stubs = '''
import Foundation
struct AppConfig { static let apiBaseURL = "https://example.invalid/api/v1" }
enum NetworkError: Error { case serverError(message: String) }
extension Notification.Name { static let apiSessionExpired = Notification.Name("testExpired") }
@MainActor final class TokenStorage {
    static let shared = TokenStorage()
    var token: String?
    var refreshToken: String?
    var generation = UUID()
    func save(accessToken: String, refreshToken: String?, rotating: Bool = false) throws {
        token = accessToken; self.refreshToken = refreshToken
        if !rotating { generation = UUID() }
    }
    func clear() { token = nil; refreshToken = nil; generation = UUID() }
}
actor Transport {
    var count = 0
    let status: Int
    let offline: Bool
    init(status: Int = 200, offline: Bool = false) { self.status = status; self.offline = offline }
    func send(_ request: URLRequest) async throws -> (Data, URLResponse) {
        count += 1
        precondition(request.url?.path == "/api/v1/auth/refresh-token")
        precondition(request.value(forHTTPHeaderField: "Authorization") == nil)
        let body = try JSONSerialization.jsonObject(with: request.httpBody!) as! [String: String]
        precondition(body == ["refreshToken": "refresh"])
        try await Task.sleep(nanoseconds: 50_000_000)
        if offline { throw URLError(.notConnectedToInternet) }
        return (Data(#"{"data":{"tokens":{"access_token":"new-access","refresh_token":"rotated"}}}"#.utf8), HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!)
    }
}
@main struct Tests {
    @MainActor static func main() async throws {
        let store = TokenStorage.shared
        try store.save(accessToken: "old", refreshToken: "refresh")
        let originalGeneration = store.generation
        let transport = Transport()
        let coordinator = SessionRefreshCoordinator(send: { try await transport.send($0) })
        try await withThrowingTaskGroup(of: String.self) { group in
            for _ in 0..<20 { group.addTask { try await coordinator.refresh() } }
            for try await value in group { precondition(value == "new-access") }
        }
        let count = await transport.count
        precondition(count == 1 && store.refreshToken == "rotated")
        precondition(store.generation == originalGeneration)
        precondition(coordinator.wasRefreshed(authorization: "Bearer old"))
        try store.save(accessToken: "other-account", refreshToken: "refresh")
        precondition(!coordinator.wasRefreshed(authorization: "Bearer old"))

        let delayed = SessionRefreshCoordinator(send: { try await transport.send($0) })
        let pending = Task { try await delayed.refresh() }
        try await Task.sleep(nanoseconds: 10_000_000)
        store.clear()
        do { _ = try await pending.value; fatalError("Logged-out session restored") } catch is CancellationError { }
        precondition(store.token == nil)

        try store.save(accessToken: "old", refreshToken: "refresh")
        let offline = Transport(offline: true)
        let offlineCoordinator = SessionRefreshCoordinator(send: { try await offline.send($0) })
        do { _ = try await offlineCoordinator.refresh(); fatalError("Expected offline failure") } catch is URLError { }
        precondition(store.token == "old" && store.refreshToken == "refresh")

        let rejected = Transport(status: 401)
        let rejectedCoordinator = SessionRefreshCoordinator(send: { try await rejected.send($0) })
        do { _ = try await rejectedCoordinator.refresh(); fatalError("Expected rejection") } catch is NetworkError { }
        precondition(store.token == nil && store.refreshToken == nil)
        print("Refresh concurrency, rotation, logout race, offline and rejection checks passed.")
    }
}
'''
with tempfile.TemporaryDirectory(prefix='meydan-refresh-tests-') as temp:
    path = pathlib.Path(temp)
    (path / 'RefreshTests.swift').write_text(stubs + coordinator)
    subprocess.run(['swiftc', '-swift-version', '6', '-module-cache-path', '/tmp/meydan-swift-cache', str(root / 'Meydan-IOS/Models/AuthModel.swift'), str(root / 'Meydan-IOS/Core/Network/AuthSessionPolicy.swift'), str(path / 'RefreshTests.swift'), '-o', str(path / 'tests')], check=True)
    subprocess.run([str(path / 'tests')], check=True)
