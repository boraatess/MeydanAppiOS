//
//  RoomService.swift
//  Meydan-IOS
//
//  Created by bora ateş on 7.05.2026.
//

import Foundation
import Alamofire
import FirebaseDatabase

@MainActor
protocol RoomServiceProtocol: Sendable {
    func createRoom(request: CreateRoomRequest) async throws -> CreateRoomResponse
    func updateRoom(id: String, request: UpdateRoomRequest) async throws -> UpdateRoomResponse
    func deleteRoom(id: String) async throws -> RoomActionResponse
    func startRoom(id: String) async throws -> RoomStatusResponse
    func endRoom(id: String) async throws -> EndRoomResponse
    func scheduleRoomClosure(id: String) async throws -> RoomActionResponse
    func joinRoomViewers(id: String) async throws -> RoomActionResponse
    func leaveRoomViewers(id: String) async throws -> RoomActionResponse
    func fetchRooms() async throws -> RoomsResponse
    func fetchHomeRooms() async throws -> [Room]
    func fetchHomePage(page: Int, limit: Int) async throws -> (rooms: [Room], pagination: RoomFeedPagination?)
    func fetchRooms(forUserId userId: String) async throws -> UserRoomsResponse
    func fetchRoom(id: String) async throws -> RoomResponse
    func inviteUser(request: RoomInviteRequest) async throws -> RoomActionResponse
    func banUser(request: BanRoomUserRequest) async throws -> RoomActionResponse
    func notifyMention(request: RoomMentionNotificationRequest) async throws -> RoomActionResponse
    func fetchExplore(page: Int, limit: Int) async throws -> RoomExploreResponse
    func createPoll(request: CreatePollRequest) async throws -> CreatePollResponse
    func votePoll(request: VotePollRequest) async throws -> VotePollResponse
    func endPoll(roomId: String) async throws -> RoomActionResponse
    func fetchRoomShareURL(id: String) async throws -> ShareURLResponse
    func fetchRoomViewers(id: String) async throws -> RoomViewersResponse
}

@MainActor
final class RoomService: RoomServiceProtocol {
    
    static let shared = RoomService()
    private let baseURL = AppConfig.apiBaseURL
    private let iso8601Formatter: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()
    private let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "tr_TR")
        formatter.dateFormat = "dd.MM.yy HH:mm"
        return formatter
    }()

    private init() {}

    #if DEBUG
    private var probedViewerRoomIds = Set<String>()

    private func debugProbeViewers(roomId: String) async {
        guard probedViewerRoomIds.insert(roomId).inserted else { return }
        let url = "\(baseURL)/rooms/\(roomId)/viewers"
        let response = await APIClient.session.request(url, method: .get, headers: buildHeaders())
            .serializingData().response
        print("DEBUG: [VIEWERS API PROBE] GET \(url)")
        print("DEBUG: [VIEWERS API PROBE] HTTP \(response.response?.statusCode ?? 0)")
        print("DEBUG: [VIEWERS API PROBE] BODY \(response.data.flatMap { String(data: $0, encoding: .utf8) } ?? "<empty>")")
        if let error = response.error {
            print("DEBUG: [VIEWERS API PROBE] ERROR \(error.localizedDescription)")
        }
    }
    #endif

    func createRoom(request: CreateRoomRequest) async throws -> CreateRoomResponse {
        let url = "\(baseURL)/rooms"
        return try await performRequest(url: url, method: .post, parameters: request)
    }

    func updateRoom(id: String, request: UpdateRoomRequest) async throws -> UpdateRoomResponse {
        let url = "\(baseURL)/rooms/\(id)"
        return try await performRequest(url: url, method: .put, parameters: request)
    }

    func deleteRoom(id: String) async throws -> RoomActionResponse {
        let url = "\(baseURL)/rooms/\(id)"
        return try await performRequest(url: url, method: .delete, parameters: Optional<EmptyParameters>.none)
    }

    func startRoom(id: String) async throws -> RoomStatusResponse {
        let url = "\(baseURL)/rooms/\(id)/start"
        return try await performRequest(url: url, method: .post, parameters: Optional<EmptyParameters>.none)
    }


    func endRoom(id: String) async throws -> EndRoomResponse {
        let url = "\(baseURL)/rooms/\(id)/end"
        return try await performRequest(url: url, method: .post, parameters: Optional<EmptyParameters>.none)
    }

    func scheduleRoomClosure(id: String) async throws -> RoomActionResponse {
        let url = "\(baseURL)/rooms/\(id)/end"
        return try await performRequest(url: url, method: .post, parameters: Optional<EmptyParameters>.none)
    }

    func joinRoomViewers(id: String) async throws -> RoomActionResponse {
        let url = "\(baseURL)/rooms/viewers/join"
        let request = RoomViewersMutationRequest(roomId: id)
        return try await performRequest(url: url, method: .post, parameters: request)
    }

    func leaveRoomViewers(id: String) async throws -> RoomActionResponse {
        let url = "\(baseURL)/rooms/viewers/leave"
        let request = RoomViewersMutationRequest(roomId: id)
        return try await performRequest(url: url, method: .post, parameters: request)
    }

    func fetchRooms() async throws -> RoomsResponse {
        let url = "\(baseURL)/rooms/home?page=1&limit=20"
        return try await performRequest(url: url, method: .get, parameters: Optional<EmptyParameters>.none)
    }

    func fetchHomePage(page: Int, limit: Int) async throws -> (rooms: [Room], pagination: RoomFeedPagination?) {
        let url = "\(baseURL)/rooms/home?page=\(page)&limit=\(limit)"
        let response: RoomsResponse = try await performRequest(url: url, method: .get, parameters: Optional<EmptyParameters>.none)
        let rooms = response.rooms ?? (response.results.followedRooms + response.results.interestRooms)
        return (rooms.map(makeHomeRoom), response.pagination)
    }

    func fetchHomeRooms() async throws -> [Room] {
        let response = try await fetchRooms()
        let allApiRooms = response.rooms ?? (response.results.followedRooms + response.results.interestRooms)

        var uniqueRooms: [RoomResponse] = []
        var seenIds = Set<String>()

        for room in allApiRooms where !seenIds.contains(room._id) {
            uniqueRooms.append(room)
            seenIds.insert(room._id)
        }

        return uniqueRooms.map(makeHomeRoom)
    }

    func fetchRooms(forUserId userId: String) async throws -> UserRoomsResponse {
        let url = "\(baseURL)/rooms/user/\(userId)?page=1&limit=20"
        return try await performRequest(url: url, method: .get, parameters: Optional<EmptyParameters>.none)
    }

    func fetchRoom(id: String) async throws -> RoomResponse {
        let url = "\(baseURL)/rooms/\(id)"
        let response: RoomSingleResponse = try await performRequest(
            url: url,
            method: .get,
            parameters: Optional<EmptyParameters>.none
        )
        return response.room
    }

    func banUser(request: BanRoomUserRequest) async throws -> RoomActionResponse {
        let url = "\(baseURL)/rooms/ban"
        return try await performRequest(url: url, method: .post, parameters: request)
    }

    func inviteUser(request: RoomInviteRequest) async throws -> RoomActionResponse {
        let url = "\(baseURL)/rooms/invite"
        return try await performRequest(url: url, method: .post, parameters: request)
    }

    func notifyMention(request: RoomMentionNotificationRequest) async throws -> RoomActionResponse {
        let url = "\(baseURL)/rooms/mention"
        return try await performRequest(url: url, method: .post, parameters: request)
    }

    func fetchExplore(page: Int = 1, limit: Int = 20) async throws -> RoomExploreResponse {
        let url = "\(baseURL)/rooms/discover"
        let parameters = RoomExploreQuery(page: page, limit: limit)
        return try await performRequest(url: url, method: .get, parameters: parameters)
    }

    func createPoll(request: CreatePollRequest) async throws -> CreatePollResponse {
        let url = "\(baseURL)/rooms/polls"
        return try await performRequest(url: url, method: .post, parameters: request)
    }

    func endPoll(roomId: String) async throws -> RoomActionResponse {
        let url = "\(baseURL)/rooms/\(roomId)/polls/end"
        return try await performRequest(url: url, method: .post, parameters: Optional<EmptyParameters>.none)
    }

    func votePoll(request: VotePollRequest) async throws -> VotePollResponse {
        let url = "\(baseURL)/rooms/polls/vote"
        return try await performRequest(url: url, method: .post, parameters: request)
    }

    func fetchRoomShareURL(id: String) async throws -> ShareURLResponse {
        let url = "\(baseURL)/rooms/share/\(id)"
        return try await performRequest(url: url, method: .get, parameters: Optional<EmptyParameters>.none)
    }

    func fetchRoomViewers(id: String) async throws -> RoomViewersResponse {
        let roomId = id.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !roomId.isEmpty, roomId.rangeOfCharacter(from: CharacterSet(charactersIn: ".#$[]/")) == nil else {
            throw NetworkError.serverError(message: "Oda bilgisi geçersiz.")
        }
        #if DEBUG
        await debugProbeViewers(roomId: roomId)
        #endif
        try await FirebaseAuthSessionManager.validateChatSession()
        let reference = Database.database(url: "https://meydan-new.europe-west1.firebasedatabase.app")
            .reference().child("rooms").child(roomId).child("viewers")
        let snapshot = try await reference.getData()
        guard snapshot.exists() else { return RoomViewersResponse(viewers: []) }
        var viewers: [HostResponse] = []
        let children = snapshot.children.allObjects.compactMap { $0 as? DataSnapshot }
        for child in children {
            guard var value = child.value as? [String: Any] else {
                throw NetworkError.serverError(message: "Katılımcı bilgileri işlenemedi.")
            }
            // RTDB child keys are the canonical API user IDs.
            value["_id"] = child.key
            let data = try JSONSerialization.data(withJSONObject: value)
            viewers.append(try JSONDecoder().decode(HostResponse.self, from: data))
        }
        return RoomViewersResponse(viewers: viewers.sorted { $0._id < $1._id })
    }

    private func buildHeaders() -> HTTPHeaders {
        var headers: HTTPHeaders = ["Content-Type": "application/json"]
        if let token = TokenStorage.shared.token, !token.isEmpty {
            headers.add(name: "Authorization", value: "Bearer \(token)")
        }
        return headers
    }

    private func makeHomeRoom(from apiRoom: RoomResponse) -> Room {
        let viewersCount = 0 // Live count is fetched from RTDB, not historical finalViewersCount.
        let isLive = apiRoom.status == 1

        let creatorName: String
        if !apiRoom.host.username.isEmpty {
            creatorName = "@" + apiRoom.host.username
        } else if !apiRoom.host.fullName.isEmpty {
            creatorName = apiRoom.host.fullName
        } else {
            creatorName = "unknown"
        }

        let creatorImageName: String
        if let avatar = apiRoom.host.profileAvatar, !avatar.isEmpty {
            creatorImageName = avatar
        } else {
            creatorImageName = "person.crop.circle.fill"
        }

        let imageUrl = apiRoom.image?.isEmpty == false ? apiRoom.image! : "photo.artframe"

        var scheduledDate: Date? = nil
        var scheduledText = ""
        if !isLive, let dateString = apiRoom.date {
            if let date = iso8601Formatter.date(from: dateString) {
                scheduledDate = date
                scheduledText = dateFormatter.string(from: date)
            }
        }

        return Room(
            roomId: apiRoom._id,
            creatorUserId: apiRoom.host._id,
            title: apiRoom.title,
            imageUrl: imageUrl,
            viewersCount: viewersCount,
            creatorName: creatorName,
            creatorUsername: apiRoom.host.username,
            creatorFullName: apiRoom.host.fullName,
            creatorImageName: creatorImageName,
            isLive: isLive,
            scheduledDate: scheduledDate,
            scheduledText: scheduledText,
            categoryId: apiRoom.category?._id,
            categoryName: apiRoom.category?.name,
            lifecycleStatus: apiRoom.lifecycleStatus
        )
    }

    private func performRequest<T, P>(
        url: String,
        method: HTTPMethod,
        parameters: P?
    ) async throws -> T where T: Decodable & Sendable, P: Encodable & Sendable {
        try await withCheckedThrowingContinuation { continuation in
            let request: DataRequest
            if method == .get {
                request = APIClient.session.request(
                    url,
                    method: .get,
                    parameters: parameters,
                    encoder: URLEncodedFormParameterEncoder.default,
                    headers: buildHeaders()
                )
            } else if let parameters {
                request = APIClient.session.request(
                    url,
                    method: method,
                    parameters: parameters,
                    encoder: JSONParameterEncoder.default,
                    headers: buildHeaders()
                )
            } else {
                request = APIClient.session.request(url, method: method, headers: buildHeaders())
            }

            print("request url : \(url)")
            
            print("DEBUG: [\(method.rawValue)] \(url)")
            if let parameters,
               let bodyData = try? JSONEncoder().encode(parameters),
               let bodyString = String(data: bodyData, encoding: .utf8) {
                print("DEBUG: Request Body: \(bodyString)")
            }

            request
                .validate()
                .responseData { response in
                    if let data = response.data, let body = String(data: data, encoding: .utf8) {
                        print("DEBUG: Response Code: \(response.response?.statusCode ?? 0)")
                        print("DEBUG: Response Body: \(body)")
                    }

                    #if DEBUG
                    if url.contains("/rooms/home?"), let data = response.data,
                       let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
                       let payload = root["data"] as? [String: Any] {
                        print("DEBUG: [HOME PAGINATION] \(payload["pagination"] ?? "<missing>")")
                        let rooms = payload["rooms"] as? [[String: Any]] ?? []
                        if rooms.isEmpty { print("DEBUG: [HOME VIEWER FIELDS] Liste boş; oda alanları doğrulanamaz.") }
                        for room in rooms {
                            let fields = room.filter {
                                let key = $0.key.lowercased()
                                return key.contains("viewer") || key.contains("participant") || key.contains("count")
                            }
                            print("DEBUG: [HOME VIEWER FIELDS] roomId=\(room["_id"] ?? room["id"] ?? "?") fields=\(fields)")
                        }
                    }
                    #endif
                    switch response.result {
                    case .success(let data):
                        do {
                            // Action endpoints may acknowledge success with HTTP 204 and no JSON body.
                            let responseData = data.isEmpty && response.response?.statusCode == 204
                                ? Data("{}".utf8) : data
                            let decoded = try JSONDecoder().decode(T.self, from: responseData)
                            continuation.resume(returning: decoded)
                        } catch {
                            print("ERROR: Decoding error for \(T.self): \(error)")
                            continuation.resume(throwing: NetworkError.serverError(message: "Sunucu yanıtı çözümlenemedi."))
                        }
                    case .failure(let afError):
                        continuation.resume(throwing: Self.mapError(data: response.data, statusCode: response.response?.statusCode, fallback: afError.localizedDescription))
                    }
                }
        }
    }

    nonisolated private static func mapError(data: Data?, statusCode: Int?, fallback: String) -> Error {
        let fallback = RoomHTTPErrorMessage.message(statusCode: statusCode, networkFallback: fallback)
        guard let data else {
            return NetworkError.serverError(message: fallback)
        }

        if let arrayError = try? JSONDecoder().decode(ErrorArrayResponse.self, from: data),
           let first = arrayError.errors.first,
           !first.isEmpty {
            return NetworkError.serverError(message: first)
        }

        if let errorResponse = try? JSONDecoder().decode(ErrorResponse.self, from: data) {
            let message = [errorResponse.message, errorResponse.error]
                .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
                .first { !$0.isEmpty }
            return NetworkError.serverError(message: message ?? fallback)
        }

        return NetworkError.serverError(message: fallback)
    }
}
