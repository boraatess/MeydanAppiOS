struct RoomsResponse: Decodable, Sendable {
    let status: String?
    let results: RoomsResults
    let rooms: [RoomResponse]?
    let pagination: RoomFeedPagination?
    private enum CodingKeys: String, CodingKey { case status, results, data, rooms, pagination }
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        status = try container.decodeIfPresent(String.self, forKey: .status)
        if container.contains(.data) {
            let data = try container.nestedContainer(keyedBy: CodingKeys.self, forKey: .data)
            pagination = try data.decodeIfPresent(RoomFeedPagination.self, forKey: .pagination)
            rooms = try data.decode([RoomResponse].self, forKey: .rooms)
            results = RoomsResults(followedCount: nil, interestCount: nil, followedRooms: [], interestRooms: [])
        } else {
            pagination = nil
            rooms = nil
            results = try container.decode(RoomsResults.self, forKey: .results)
        }
    }
}

struct RoomsResults: Decodable, Sendable {
    let followedCount: Int?
    let interestCount: Int?
    let followedRooms: [RoomResponse]
    let interestRooms: [RoomResponse]
}

enum RoomLifecycleStatus: String, Hashable, Sendable {
    case planned = "PLANNED"
    case live = "LIVE"
    case closing = "CLOSING"
    case ended = "ENDED"
    case unknown = "UNKNOWN"

    var displayTitle: String {
        switch self {
        case .planned: return "Planlandı"
        case .live: return "Yayında"
        case .closing: return "Kapandı"
        case .ended: return "Sonlandı"
        case .unknown: return "Durum bilinmiyor"
        }
    }

    var code: Int {
        switch self {
        case .planned: return 0
        case .live: return 1
        case .ended: return 2
        case .closing: return 3
        case .unknown: return -1
        }
    }

    init(code: Int) {
        switch code {
        case 0: self = .planned
        case 1: self = .live
        case 2: self = .ended
        case 3: self = .closing
        default: self = .unknown
        }
    }

    init(apiValue: String) {
        switch apiValue.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() {
        case "PLANNED", "PLANNING", "SCHEDULED", "PENDING": self = .planned
        case "LIVE": self = .live
        case "CLOSING": self = .closing
        case "ENDED", "FINISHED", "COMPLETED": self = .ended
        default: self = .unknown
        }
    }
}

struct RoomResponse: Decodable, Sendable {
    let _id: String
    let host: HostResponse
    let title: String
    let image: String?
    let coverImage: String?
    let category: CategoryResponse?
    let status: Int
    let lifecycleStatus: RoomLifecycleStatus
    var isClosing: Bool { lifecycleStatus == .closing }
    let date: String?
    let details: [RoomDetailResponse]?
    let createdAt: String?
    let updatedAt: String?

    private enum CodingKeys: String, CodingKey {
        case _id
        case id
        case host
        case title
        case name
        case image
        case coverImage
        case croppedCoverImage
        case category
        case status
        case date
        case details
        case createdAt
        case updatedAt
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        _id = (try? container.decode(String.self, forKey: ._id))
            ?? (try? container.decode(String.self, forKey: .id))
            ?? ""
        host = (try? container.decode(HostResponse.self, forKey: .host)) ?? HostResponse.placeholder
        title = (try? container.decode(String.self, forKey: .title))
            ?? (try? container.decode(String.self, forKey: .name))
            ?? ""
        coverImage = try? container.decode(String.self, forKey: .coverImage)
        image = (try? container.decode(String.self, forKey: .croppedCoverImage))
            ?? (try? container.decode(String.self, forKey: .image)) ?? coverImage
        category = try? container.decode(CategoryResponse.self, forKey: .category)
        if let numericStatus = try? container.decode(Int.self, forKey: .status) {
            status = numericStatus
            lifecycleStatus = RoomLifecycleStatus(code: numericStatus)
        } else if let namedStatus = try? container.decode(String.self, forKey: .status) {
            lifecycleStatus = RoomLifecycleStatus(apiValue: namedStatus)
            status = lifecycleStatus.code
        } else {
            status = -1
            lifecycleStatus = .unknown
        }
        date = try? container.decode(String.self, forKey: .date)
        details = try? container.decode([RoomDetailResponse].self, forKey: .details)
        createdAt = try? container.decode(String.self, forKey: .createdAt)
        updatedAt = try? container.decode(String.self, forKey: .updatedAt)
    }
}
/*
  {"status":"OK",
        "results":{
                    "followedCount":0,
                    "interestCount":0,
                    "followedRooms":[],
                    "interestRooms":[]
                }
 
 }

 
 */
struct HostResponse: Decodable, Sendable {
    let _id: String
    let fullName: String
    let username: String
    let profile: ProfileResponse?
    let avatar: String?

    var profileAvatar: String? {
        [avatar, profile?.avatar]
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first { !$0.isEmpty }
    }

    static let placeholder = HostResponse(_id: "", fullName: "", username: "", profile: nil, avatar: nil)

    private enum CodingKeys: String, CodingKey {
        case _id
        case id
        case fullName
        case username
        case profile
        case avatar
        case image
        case imageUrl
        case profileImage
        case profileImageURL
        case user
        case viewer
        case participant
    }

    init(_id: String, fullName: String, username: String, profile: ProfileResponse?, avatar: String? = nil) {
        self._id = _id
        self.fullName = fullName
        self.username = username
        self.profile = profile
        self.avatar = avatar
    }

    init(from decoder: Decoder) throws {
        if let username = try? decoder.singleValueContainer().decode(String.self) {
            self._id = ""
            self.fullName = ""
            self.username = username
            self.profile = nil
            self.avatar = nil
            return
        }

        let container = try decoder.container(keyedBy: CodingKeys.self)
        let nestedUser = (try? container.decode(HostResponse.self, forKey: .user))
            ?? (try? container.decode(HostResponse.self, forKey: .viewer))
            ?? (try? container.decode(HostResponse.self, forKey: .participant))

        _id = (try? container.decode(String.self, forKey: ._id))
            ?? (try? container.decode(String.self, forKey: .id))
            ?? nestedUser?._id
            ?? ""
        fullName = (try? container.decode(String.self, forKey: .fullName))
            ?? nestedUser?.fullName
            ?? ""
        username = (try? container.decode(String.self, forKey: .username))
            ?? nestedUser?.username
            ?? ""
        profile = (try? container.decode(ProfileResponse.self, forKey: .profile))
            ?? nestedUser?.profile
        avatar = (try? container.decode(String.self, forKey: .avatar))
            ?? (try? container.decode(String.self, forKey: .image))
            ?? (try? container.decode(String.self, forKey: .imageUrl))
            ?? (try? container.decode(String.self, forKey: .profileImage))
            ?? (try? container.decode(String.self, forKey: .profileImageURL))
            ?? nestedUser?.avatar
    }
}

struct ProfileResponse: Decodable, Sendable, Equatable {
    let avatar: String?
}

struct CategoryResponse: Decodable, Sendable {
    let _id: String
    let name: String

    private enum CodingKeys: String, CodingKey {
        case _id
        case id
        case name
    }

    init(from decoder: Decoder) throws {
        if let id = try? decoder.singleValueContainer().decode(String.self) {
            self._id = id
            self.name = ""
            return
        }

        let container = try decoder.container(keyedBy: CodingKeys.self)
        _id = (try? container.decode(String.self, forKey: ._id))
            ?? (try? container.decode(String.self, forKey: .id))
            ?? ""
        name = (try? container.decode(String.self, forKey: .name)) ?? ""
    }
}

struct RoomDetailResponse: Decodable, Sendable {
    let finalViewersCount: Int?
    let startDate: String?
}
