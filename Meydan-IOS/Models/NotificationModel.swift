import Foundation

enum NotificationButtonStyle {
    case none
    case active
    case disabled
}

enum NotificationActionKind: Equatable {
    case none
    case openProfile
    case openRoom
    case browseRoom
    case expiredRoom
}

struct NotificationItem: Identifiable, Equatable {
    let id: String
    let imageUrl: String
    let title: String
    let message: String
    let time: String
    var isRead: Bool
    var buttonTitle: String? = nil
    var buttonStyle: NotificationButtonStyle = .none
    var actionKind: NotificationActionKind
    let roomId: String?
    let actorUserId: String?
    let actorName: String?
    let actorUsername: String?
    let type: String?
    let createdAt: Date?

    mutating func updateRoomStatus(_ status: Int?) {
        guard actionKind == .openRoom || actionKind == .expiredRoom || actionKind == .browseRoom else { return }
        let isLive = status == 1
        buttonTitle = isLive ? "Sohbete Katıl" : "Sohbet Sona Erdi"
        buttonStyle = isLive ? .active : .disabled
        actionKind = isLive ? .openRoom : .expiredRoom
    }
}

// MARK: - API Models

struct FCMSubscribeRequest: Encodable, Sendable {
    let fcmToken: String
}

struct RoomNotificationRequest: Encodable, Sendable {
    let fcmToken: String
    let roomId: String
}

struct NotificationActionResponse: Decodable, Sendable {
    let success: Bool?
    let status: String?
    let message: String?
}

struct NotificationsListResponse: Decodable, Sendable {
    let status: String?
    let count: Int?
    let unreadCount: Int?
    let page: Int?
    let limit: Int?
    let totalPages: Int?
    let notifications: [NotificationResponse]

    private enum CodingKeys: String, CodingKey {
        case status, count, total, unreadCount, page, limit, totalPages
        case notifications, data, results, items, list
    }

    init(from decoder: Decoder) throws {
        if let list = try? decoder.singleValueContainer().decode([NotificationResponse].self) {
            status = nil
            count = list.count
            notifications = list
            unreadCount = nil
            page = nil
            limit = nil
            totalPages = nil
            return
        }
        let root = try decoder.container(keyedBy: CodingKeys.self)
        status = try root.decodeIfPresent(String.self, forKey: .status)
        let payload = (try? root.nestedContainer(keyedBy: CodingKeys.self, forKey: .data))
            ?? (try? root.nestedContainer(keyedBy: CodingKeys.self, forKey: .results)) ?? root
        count = try payload.decodeIfPresent(Int.self, forKey: .total)
            ?? payload.decodeIfPresent(Int.self, forKey: .count)
        unreadCount = try payload.decodeIfPresent(Int.self, forKey: .unreadCount)
        page = try payload.decodeIfPresent(Int.self, forKey: .page)
        limit = try payload.decodeIfPresent(Int.self, forKey: .limit)
        totalPages = try payload.decodeIfPresent(Int.self, forKey: .totalPages)
        for key in [CodingKeys.notifications, .items, .list, .data, .results] where payload.contains(key) {
            notifications = try payload.decode([NotificationResponse].self, forKey: key)
            return
        }
        throw DecodingError.keyNotFound(CodingKeys.notifications, .init(
            codingPath: payload.codingPath, debugDescription: "Notification list missing"
        ))
    }
}

struct NotificationResponse: Decodable, Sendable {
    let id: String
    let type: String?
    let title: String?
    let message: String?
    let body: String?
    let content: String?
    let isRead: Bool?
    let read: Bool?
    let createdAt: String?
    let roomId: String?
    let relatedId: String?
    let room: NotificationRoomResponse?
    let sender: HostResponse?
    let user: HostResponse?
    let actor: HostResponse?
    let follower: HostResponse?
    let fromUser: HostResponse?
    let avatar: String?
    let imageUrl: String?
    let profileImageURL: String?
    let directUsername: String?
    let directFullName: String?

    private enum CodingKeys: String, CodingKey {
        case id
        case _id
        case type
        case notificationType
        case title
        case message
        case body
        case content
        case isRead
        case read
        case createdAt
        case roomId
        case relatedId
        case room
        case sender
        case user
        case actor
        case follower
        case fromUser
        case from
        case avatar
        case imageUrl
        case profileImage
        case profileImageURL
        case username
        case senderUsername
        case actorUsername
        case followerUsername
        case fullName
        case name
        case data
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? container.decode(String.self, forKey: .id))
            ?? (try? container.decode(String.self, forKey: ._id))
            ?? UUID().uuidString
        type = (try? container.decode(String.self, forKey: .type))
            ?? (try? container.decode(String.self, forKey: .notificationType))
        title = try? container.decode(String.self, forKey: .title)
        message = (try? container.decode(String.self, forKey: .message))
            ?? (try? container.decode(String.self, forKey: .body))
            ?? (try? container.decode(String.self, forKey: .content))
        body = try? container.decode(String.self, forKey: .body)
        content = try? container.decode(String.self, forKey: .content)
        isRead = (try? container.decode(Bool.self, forKey: .isRead))
            ?? (try? container.decode(Bool.self, forKey: .read))
        read = try? container.decode(Bool.self, forKey: .read)
        createdAt = try? container.decode(String.self, forKey: .createdAt)
        let dataContainer = try? container.nestedContainer(keyedBy: CodingKeys.self, forKey: .data)
        roomId = (try? container.decode(String.self, forKey: .roomId))
            ?? (try? dataContainer?.decode(String.self, forKey: .roomId))
        relatedId = (try? container.decode(String.self, forKey: .relatedId))
            ?? (try? dataContainer?.decode(String.self, forKey: .relatedId))
        room = (try? container.decode(NotificationRoomResponse.self, forKey: .room))
            ?? (try? dataContainer?.decode(NotificationRoomResponse.self, forKey: .room))

        let rootSender = (try? container.decode(HostResponse.self, forKey: .sender))
            ?? (try? container.decode(HostResponse.self, forKey: .user))
            ?? (try? container.decode(HostResponse.self, forKey: .actor))
            ?? (try? container.decode(HostResponse.self, forKey: .follower))
            ?? (try? container.decode(HostResponse.self, forKey: .fromUser))
            ?? (try? container.decode(HostResponse.self, forKey: .from))
        let nestedSender = (try? dataContainer?.decode(HostResponse.self, forKey: .sender))
            ?? (try? dataContainer?.decode(HostResponse.self, forKey: .user))
            ?? (try? dataContainer?.decode(HostResponse.self, forKey: .actor))
            ?? (try? dataContainer?.decode(HostResponse.self, forKey: .follower))
        sender = rootSender ?? nestedSender
        user = try? container.decode(HostResponse.self, forKey: .user)
        actor = try? container.decode(HostResponse.self, forKey: .actor)
        follower = try? container.decode(HostResponse.self, forKey: .follower)
        fromUser = try? container.decode(HostResponse.self, forKey: .fromUser)
        avatar = (try? container.decode(String.self, forKey: .avatar))
            ?? (try? dataContainer?.decode(String.self, forKey: .avatar))
        imageUrl = (try? container.decode(String.self, forKey: .imageUrl))
            ?? (try? container.decode(String.self, forKey: .profileImage))
            ?? (try? dataContainer?.decode(String.self, forKey: .imageUrl))
            ?? (try? dataContainer?.decode(String.self, forKey: .profileImage))
        profileImageURL = (try? container.decode(String.self, forKey: .profileImageURL))
            ?? (try? dataContainer?.decode(String.self, forKey: .profileImageURL))

        let rootUsername = (try? container.decode(String.self, forKey: .username))
            ?? (try? container.decode(String.self, forKey: .senderUsername))
            ?? (try? container.decode(String.self, forKey: .actorUsername))
            ?? (try? container.decode(String.self, forKey: .followerUsername))
        let nestedUsername = (try? dataContainer?.decode(String.self, forKey: .username))
            ?? (try? dataContainer?.decode(String.self, forKey: .senderUsername))
            ?? (try? dataContainer?.decode(String.self, forKey: .actorUsername))
            ?? (try? dataContainer?.decode(String.self, forKey: .followerUsername))

        directUsername = rootUsername ?? nestedUsername

        directFullName = (try? container.decode(String.self, forKey: .fullName))
            ?? (try? container.decode(String.self, forKey: .name))
            ?? (try? dataContainer?.decode(String.self, forKey: .fullName))
            ?? (try? dataContainer?.decode(String.self, forKey: .name))
    }
}

struct NotificationRoomResponse: Decodable, Sendable {
    let id: String?
    let title: String?
    let status: Int?

    private enum CodingKeys: String, CodingKey {
        case id
        case _id
        case title
        case status
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? container.decode(String.self, forKey: .id))
            ?? (try? container.decode(String.self, forKey: ._id))
        title = try? container.decode(String.self, forKey: .title)
        if let numericStatus = try? container.decode(Int.self, forKey: .status) {
            status = numericStatus
        } else if let namedStatus = try? container.decode(String.self, forKey: .status) {
            switch namedStatus.uppercased() {
            case "LIVE": status = 1
            case "ENDED", "FINISHED", "COMPLETED": status = 2
            case "SCHEDULED", "PLANNED", "PENDING": status = 0
            default: status = nil
            }
        } else {
            status = nil
        }
    }
}

// MARK: - Mapping

enum NotificationMapper {
    private static let displayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "tr_TR")
        formatter.dateFormat = "HH.mm EEEE"
        return formatter
    }()

    static func map(_ response: NotificationResponse) -> NotificationItem {
        let actor = response.sender
        var username = actor?.username.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if username.isEmpty, let direct = response.directUsername?.trimmingCharacters(in: .whitespacesAndNewlines), !direct.isEmpty {
            username = direct
        }

        var fullName = actor?.fullName.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if fullName.isEmpty, let direct = response.directFullName?.trimmingCharacters(in: .whitespacesAndNewlines), !direct.isEmpty {
            fullName = direct
        }

        let avatar = [actor?.profileAvatar, response.avatar, response.imageUrl, response.profileImageURL]
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first { !$0.isEmpty } ?? ""

        let searchableTypeText = [
            response.type,
            response.title,
            response.message,
            response.body,
            response.content
        ]
            .compactMap { $0 }
            .joined(separator: " ")
            .uppercased()

        let exactType = response.type?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .uppercased() ?? ""

        let roomStatus = response.room?.status
        let action = resolveAction(exactType: exactType, roomStatus: roomStatus)

        let isFollowNotification = exactType.contains("FOLLOW")
            || exactType.contains("TAKIP")
            || searchableTypeText.contains("TAKİP")
            || searchableTypeText.contains("TAKIP")
            || action.kind == .openProfile

        // Metin içinde @kullaniciadi geçiyorsa yakalayalım
        if username.isEmpty {
            let combined = "\(response.title ?? "") \(response.message ?? "") \(response.body ?? "")"
            if let match = combined.range(of: #"@([A-Za-z0-9_.]+)"#, options: .regularExpression) {
                let candidate = String(combined[match]).trimmingCharacters(in: CharacterSet(charactersIn: "@"))
                if !candidate.isEmpty {
                    username = candidate
                }
            }
        }

        let cleanUsername = username.trimmingCharacters(in: CharacterSet(charactersIn: "@"))
        let formattedUsername = cleanUsername.isEmpty ? "" : "@\(cleanUsername)"
        let cleanFullName = fullName

        let resolvedTitle: String
        let resolvedMessage: String

        if isFollowNotification {
            // Yeni takipçi bildiriminde kullanıcı adını da gösterelim
            if !cleanFullName.isEmpty && !cleanUsername.isEmpty && cleanFullName.caseInsensitiveCompare(cleanUsername) != .orderedSame {
                resolvedTitle = "\(cleanFullName) (\(formattedUsername))"
            } else if !cleanUsername.isEmpty {
                resolvedTitle = formattedUsername
            } else if !cleanFullName.isEmpty {
                resolvedTitle = cleanFullName
            } else if let title = response.title, !title.isEmpty {
                resolvedTitle = title
            } else {
                resolvedTitle = "Yeni Takipçi"
            }

            let rawMsg = response.message ?? response.body ?? response.content ?? ""
            if rawMsg.isEmpty || rawMsg.localizedCaseInsensitiveContains("yeni takipçi") {
                resolvedMessage = "seni takip etmeye başladı."
            } else if rawMsg.localizedCaseInsensitiveContains("takip") {
                resolvedMessage = "seni takip etmeye başladı."
            } else {
                resolvedMessage = rawMsg
            }
        } else {
            if let title = response.title, !title.isEmpty {
                resolvedTitle = title
            } else if !cleanUsername.isEmpty {
                resolvedTitle = formattedUsername
            } else if !cleanFullName.isEmpty {
                resolvedTitle = cleanFullName
            } else {
                resolvedTitle = "Meydan"
            }
            resolvedMessage = response.message ?? response.body ?? response.content ?? ""
        }

        let createdDate = parseDate(response.createdAt)
        let directRoomId = response.roomId ?? response.room?.id
        let resolvedRoomId: String?
        switch action.kind {
        case .openRoom, .browseRoom, .expiredRoom:
            resolvedRoomId = directRoomId ?? response.relatedId
        case .none, .openProfile:
            resolvedRoomId = directRoomId
        }

        return NotificationItem(
            id: response.id,
            imageUrl: avatar.isEmpty ? iconName(for: exactType.isEmpty ? searchableTypeText : exactType) : avatar,
            title: resolvedTitle,
            message: resolvedMessage,
            time: createdDate.map { displayFormatter.string(from: $0) } ?? "",
            isRead: response.isRead ?? response.read ?? false,
            buttonTitle: isFollowNotification ? "Gözat" : action.buttonTitle,
            buttonStyle: isFollowNotification ? .active : action.buttonStyle,
            actionKind: isFollowNotification ? .openProfile : action.kind,
            roomId: resolvedRoomId,
            actorUserId: actor?._id,
            actorName: cleanFullName.isEmpty ? cleanUsername : cleanFullName,
            actorUsername: cleanUsername.isEmpty ? nil : cleanUsername,
            type: response.type,
            createdAt: createdDate
        )
    }

    static func isWithinLastDays(_ date: Date?, days: Int) -> Bool {
        guard let date else { return false }
        guard let threshold = Calendar.current.date(byAdding: .day, value: -days, to: Date()) else { return false }
        return date >= threshold
    }

    static func deduplicate(_ items: [NotificationItem]) -> [NotificationItem] {
        var seenIds = Set<String>()
        var seenFingerprints = Set<String>()
        var result: [NotificationItem] = []

        for item in items {
            let trimmedId = item.id.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmedId.isEmpty {
                if seenIds.contains(trimmedId) {
                    continue
                }
                seenIds.insert(trimmedId)
            }

            let timeKey: String
            if let date = item.createdAt {
                let bucket = Int(date.timeIntervalSince1970 / 120)
                timeKey = "\(bucket)"
            } else {
                timeKey = item.time.trimmingCharacters(in: .whitespacesAndNewlines)
            }

            let fingerprint = "\(item.type ?? "")_\(item.actorUserId ?? item.actorUsername ?? "")_\(item.roomId ?? "")_\(item.title)_\(item.message)_\(timeKey)"
            if seenFingerprints.contains(fingerprint) {
                continue
            }
            seenFingerprints.insert(fingerprint)

            result.append(item)
        }

        return result
    }

    private static func parseDate(_ value: String?) -> Date? {
        guard let value, !value.isEmpty else { return nil }

        let withFraction = ISO8601DateFormatter()
        withFraction.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = withFraction.date(from: value) { return date }

        let withoutFraction = ISO8601DateFormatter()
        withoutFraction.formatOptions = [.withInternetDateTime]
        if let date = withoutFraction.date(from: value) { return date }

        return nil
    }

    private static func iconName(for type: String) -> String {
        switch type {
        case let value where value.contains("FOLLOW"):
            return "person.crop.circle.fill"
        case let value where value.contains("MENTION"):
            return "person.crop.square.fill"
        case let value where value.contains("INVITE"):
            return "person.badge.plus"
        case let value where value.contains("LIVE"):
            return "person.circle.fill"
        case let value where value.contains("PLANNED") || value.contains("INFO"):
            return "person.crop.circle.fill"
        default:
            return "person.crop.circle.fill"
        }
    }

    private static func resolveAction(exactType: String, roomStatus: Int?) -> (buttonTitle: String?, buttonStyle: NotificationButtonStyle, kind: NotificationActionKind) {
        switch exactType {
        case "FOLLOW":
            return ("Gözat", .active, .openProfile)
        case "LIVE", "INVITE":
            if roomStatus != 1 {
                return ("Sohbet Sona Erdi", .disabled, .expiredRoom)
            }
            return ("Sohbete Katıl", .active, .openRoom)
        case "PLANNED", "MENTION", "INFO_ONLY":
            return (nil, .none, .none)
        default:
            return (nil, .none, .none)
        }
    }
}
