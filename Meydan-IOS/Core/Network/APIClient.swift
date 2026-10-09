import Foundation
import Alamofire

extension Notification.Name {
    static let apiSessionExpired = Notification.Name("meydan.apiSessionExpired")
}

enum APIClient {
    static let session = Session(interceptor: APISessionInterceptor())
}

private final class APISessionInterceptor: RequestInterceptor, @unchecked Sendable {
    func adapt(_ urlRequest: URLRequest, for session: Session,
               completion: @escaping @Sendable (Result<URLRequest, any Error>) -> Void) {
        guard let url = urlRequest.url, let baseURL = URL(string: AppConfig.apiBaseURL),
              AuthSessionPolicy.requiresAuthentication(url, baseURL: baseURL) else {
            completion(.success(urlRequest))
            return
        }
        Task { @MainActor in
            do {
                let token = try await SessionRefreshCoordinator.shared.accessToken()
                var request = urlRequest
                request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
                completion(.success(request))
            } catch { completion(.failure(error)) }
        }
    }

    func retry(_ request: Request, for session: Session, dueTo error: any Error,
               completion: @escaping @Sendable (RetryResult) -> Void) {
        guard request.response?.statusCode == 401,
              let url = request.request?.url, let baseURL = URL(string: AppConfig.apiBaseURL),
              AuthSessionPolicy.requiresAuthentication(url, baseURL: baseURL) else {
            completion(.doNotRetry)
            return
        }
        let usedToken = request.request?.value(forHTTPHeaderField: "Authorization")
        let retryCount = request.retryCount
        Task { @MainActor in
            let store = TokenStorage.shared
            guard usedToken == store.token.map({ "Bearer " + $0 }) else {
                // A concurrent refresh already replaced it, or the session changed.
                completion(retryCount == 0 && SessionRefreshCoordinator.shared.wasRefreshed(authorization: usedToken) ? .retry : .doNotRetry)
                return
            }
            guard retryCount == 0 else {
                SessionRefreshCoordinator.shared.expireSession()
                completion(.doNotRetry)
                return
            }
            do {
                _ = try await SessionRefreshCoordinator.shared.refresh()
                completion(.retry)
            } catch { completion(.doNotRetryWithError(error)) }
        }
    }
}

@MainActor
final class SessionRefreshCoordinator {
    static let shared = SessionRefreshCoordinator()
    private let send: @Sendable (URLRequest) async throws -> (Data, URLResponse)
    init(send: @escaping @Sendable (URLRequest) async throws -> (Data, URLResponse) = {
        try await URLSession.shared.data(for: $0)
    }) {
        self.send = send
    }
    private var pending: (generation: UUID, id: UUID, task: Task<String, Error>)?
    private var lastReplacement: (old: String?, new: String, generation: UUID)?
    func wasRefreshed(authorization: String?) -> Bool {
        guard let lastReplacement else { return false }
        return authorization == lastReplacement.old.map { "Bearer " + $0 }
            && TokenStorage.shared.token == lastReplacement.new
            && TokenStorage.shared.generation == lastReplacement.generation
    }
    private let expiredError = NetworkError.serverError(message: "Oturum süresi doldu. Lütfen tekrar giriş yapın.")

    func accessToken() async throws -> String {
        guard let token = TokenStorage.shared.token, !token.isEmpty else {
            if TokenStorage.shared.refreshToken != nil { return try await refresh() }
            expireSession()
            throw expiredError
        }
        return AuthSessionPolicy.isExpired(token) ? try await refresh() : token
    }

    func expireSession() {
        TokenStorage.shared.clear()
        NotificationCenter.default.post(name: .apiSessionExpired, object: nil)
    }

    func refresh() async throws -> String {
        let store = TokenStorage.shared
        let generation = store.generation
        if let pending, pending.generation == generation { return try await pending.task.value }
        guard let refreshToken = store.refreshToken, !refreshToken.isEmpty else {
            expireSession()
            throw expiredError
        }
        let oldToken = store.token
        let id = UUID()
        let task = Task<String, Error> { @MainActor in
            var request = URLRequest(url: URL(string: AppConfig.apiBaseURL + "/auth/refresh-token")!)
            request.httpMethod = "POST"
            request.timeoutInterval = 30
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONEncoder().encode(["refreshToken": refreshToken])
            // Separate transport avoids recursively intercepting the refresh request.
            let (data, response) = try await self.send(request)
            guard store.generation == generation else { throw CancellationError() }
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            #if DEBUG
            print("DEBUG: [POST] /auth/refresh-token status=\(status)")
            #endif
            if status == 401 || status == 403 {
                self.expireSession()
                throw self.expiredError
            }
            guard (200..<300).contains(status) else {
                throw NetworkError.serverError(message: "Oturum yenilenemedi. Lütfen tekrar deneyin.")
            }
            let decoded = try JSONDecoder().decode(LoginResponse.self, from: data)
            guard let accessToken = decoded.token, !accessToken.isEmpty else {
                throw NetworkError.serverError(message: "Oturum yenileme yanıtında access token bulunamadı.")
            }
            try store.save(accessToken: accessToken, refreshToken: decoded.refreshToken ?? refreshToken, rotating: true)
            self.lastReplacement = (oldToken, accessToken, generation)
            return accessToken
        }
        pending = (generation, id, task)
        defer { if pending?.id == id { pending = nil } }
        return try await task.value
    }
}
