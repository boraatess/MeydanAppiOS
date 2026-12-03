import Foundation

struct UserProfile: Identifiable, Codable, Hashable {
    let id: String
    let name: String
    let username: String
    let bio: String
    let streamCount: Int
    let followersCount: Int
    let followingCount: Int
    let profileImageURL: String
    let email: String
    let authProvider: String?

    init(
        id: String,
        name: String,
        username: String,
        bio: String,
        streamCount: Int,
        followersCount: Int,
        followingCount: Int,
        profileImageURL: String,
        email: String,
        authProvider: String? = nil
    ) {
        self.id = id
        self.name = name
        self.username = username
        self.bio = bio
        self.streamCount = streamCount
        self.followersCount = followersCount
        self.followingCount = followingCount
        self.profileImageURL = profileImageURL
        self.email = email
        self.authProvider = authProvider
    }

    var isSocialLogin: Bool {
        switch authProvider?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "google", "apple":
            return true
        default:
            return false
        }
    }
    
    static let placeholder = UserProfile(
        id: "placeholder",
        name: "Yükleniyor...",
        username: "@user",
        bio: "",
        streamCount: 0,
        followersCount: 0,
        followingCount: 0,
        profileImageURL: "",
        email: "",
        authProvider: nil
    )
}

struct PastBroadcast: Identifiable, Hashable {
    let id: String
    let title: String
    let date: String
    let duration: String
    let imageURL: String
    let fullName: String
    let username: String
    let profileImageURL: String

    init(
        id: String = UUID().uuidString,
        title: String,
        date: String,
        duration: String,
        imageURL: String,
        fullName: String = "",
        username: String = "",
        profileImageURL: String = ""
    ) {
        self.id = id
        self.title = title
        self.date = date
        self.duration = duration
        self.imageURL = imageURL
        self.fullName = fullName
        self.username = username
        self.profileImageURL = profileImageURL
    }
}

struct ScheduledBroadcast: Identifiable, Hashable {
    let id: String
    var lifecycleStatus: RoomLifecycleStatus
    var isLive: Bool { lifecycleStatus == .live }
    var isClosing: Bool { lifecycleStatus == .closing }
    let title: String
    let date: String
    let time: String
    let imageURL: String
    let scheduledDate: Date
    let categoryId: String?
    let categoryName: String?
    let fullName: String
    let username: String
    let profileImageURL: String

    init(
        id: String = UUID().uuidString,
        lifecycleStatus: RoomLifecycleStatus = .planned,
        title: String,
        date: String,
        time: String,
        imageURL: String,
        scheduledDate: Date = Date(),
        categoryId: String? = nil,
        categoryName: String? = nil,
        fullName: String = "",
        username: String = "",
        profileImageURL: String = ""
    ) {
        self.id = id
        self.lifecycleStatus = lifecycleStatus
        self.title = title
        self.date = date
        self.time = time
        self.imageURL = imageURL
        self.scheduledDate = scheduledDate
        self.categoryId = categoryId
        self.categoryName = categoryName
        self.fullName = fullName
        self.username = username
        self.profileImageURL = profileImageURL
    }
}

extension ScheduledBroadcast {
    static func orderedForProfile(_ broadcasts: [ScheduledBroadcast]) -> [ScheduledBroadcast] {
        broadcasts.sorted {
            if $0.isLive != $1.isLive { return $0.isLive }
            if $0.scheduledDate != $1.scheduledDate { return $0.scheduledDate < $1.scheduledDate }
            return $0.id < $1.id
        }
    }

}
