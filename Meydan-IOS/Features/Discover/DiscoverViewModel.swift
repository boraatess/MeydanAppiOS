import Foundation

struct DiscoverPost: Identifiable, Equatable {
    let id = UUID()
    let roomId: String
    let creatorUserId: String
    let imageName: String
    let roomImage: String
    let title: String
    let creatorName: String
    let creatorUsername: String
    let creatorImageName: String
    let viewersCount: Int
    let status: Int
    let scheduledText: String
    let isVerified: Bool
    let categoryId: String?
    let categoryName: String?

    var isLive: Bool { status == 1 }
    var isPlanned: Bool { status == 0 }

    var statusLabel: String {
        switch status {
        case 1: return "Yayında"
        case 0: return "Planlandı"
        case 2: return "Sona Erdi"
        default: return "Durum bilinmiyor"
        }
    }

    init(
        roomId: String,
        creatorUserId: String = "",
        imageName: String,
        roomImage: String,
        title: String,
        creatorName: String,
        creatorUsername: String,
        creatorImageName: String,
        viewersCount: Int,
        status: Int = 1,
        scheduledText: String = "",
        isVerified: Bool,
        categoryId: String? = nil,
        categoryName: String? = nil
    ) {
        self.roomId = roomId
        self.creatorUserId = creatorUserId
        self.imageName = imageName
        self.roomImage = roomImage
        self.title = title
        self.creatorName = creatorName
        self.creatorUsername = creatorUsername
        self.creatorImageName = creatorImageName
        self.viewersCount = viewersCount
        self.status = status
        self.scheduledText = scheduledText
        self.isVerified = isVerified
        self.categoryId = categoryId
        self.categoryName = categoryName
    }
}

@MainActor
class DiscoverViewModel: ObservableObject {
    private struct CachedData {
        let pagination: RoomFeedPagination?
        let posts: [DiscoverPost]
        let categories: [Category]
    }

    
    @Published var posts: [DiscoverPost] = []
    @Published var categories: [Category] = []
    @Published var selectedCategory: Category?
    @Published var isLoading = false
    @Published var errorMessage: String?
    @Published var shareURL: URL? = nil
    @Published var showShareSheet = false
    @Published var roomNotificationError: String?
    @Published var shouldOpenNotificationSettings = false

    var filteredPosts: [DiscoverPost] {
        guard let selectedCategory else {
            return posts
        }

        return posts.filter { post in
            postMatchesCategory(post, category: selectedCategory)
        }
    }
    
    func fetchShareURL(roomId: String) {
        Task {
            do {
                let response = try await roomService.fetchRoomShareURL(id: roomId)
                if let urlString = response.resolvedURL, let url = URL(string: urlString) {
                    self.shareURL = url
                    self.showShareSheet = true
                } else {
                    let fallback = AppConfig.apiBaseURL + "/rooms/share/\(roomId)"
                    self.shareURL = URL(string: fallback)
                    self.showShareSheet = true
                }
            } catch {
                print("DEBUG: Share URL alınamadı: \(error.localizedDescription)")
                let fallback = AppConfig.apiBaseURL + "/rooms/share/\(roomId)"
                self.shareURL = URL(string: fallback)
                self.showShareSheet = true
            }
        }
    }
    
    private let roomService: RoomServiceProtocol
    private let hobbiesService: HobbiesServiceProtocol
    @Published private(set) var pagination: RoomFeedPagination?
    @Published private(set) var isLoadingMore = false
    @Published var loadMoreError: String?
    var hasMorePages: Bool { pagination.map { $0.page < $0.totalPages } ?? false }
    private let limit = 20
    private let cacheKey = "discover.data"
    private let cacheTTL: TimeInterval = 120
    private let iso8601Formatter: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()
    private let fallbackISO8601Formatter = ISO8601DateFormatter()
    private let scheduleDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "tr_TR")
        formatter.dateFormat = "dd.MM.yy HH:mm"
        return formatter
    }()
    
    init(roomService: RoomServiceProtocol = RoomService.shared,
         hobbiesService: HobbiesServiceProtocol = HobbiesService(baseURL: AppConfig.apiBaseURL)) {
        self.roomService = roomService
        self.hobbiesService = hobbiesService
        fetchExploreData()
        fetchCategories()
    }
    
    func fetchCategories() {
        Task {
            if let cached: CachedData = AppMemoryCache.shared.value(forKey: cacheKey, maxAge: cacheTTL),
               !cached.categories.isEmpty {
                self.categories = cached.categories
                return
            }

            do {
                let response = try await hobbiesService.fetchAllHobbies()
                self.categories = response.hobbies.map { Category(id: $0._id, name: $0.name) }
                cacheCurrentData()
            } catch {
                print("DEBUG: Categories fetch failed: \(error.localizedDescription)")
            }
        }
    }
    
    func fetchExploreData() {
        Task { await refreshExploreData(force: false) }
    }

    func toggleRoomNotification(roomId: String) {
        roomNotificationError = nil
        shouldOpenNotificationSettings = false
        Task {
            let pushManager = PushNotificationManager.shared
            await pushManager.requestPermissionAndRegister(openSettingsIfDenied: true)
            guard pushManager.permissionGranted else {
                roomNotificationError = "Bildirim izni kapalı. Ayarlar'dan Meydan bildirimlerine izin verin."
                shouldOpenNotificationSettings = true
                return
            }

            do {
                let wasSubscribed = pushManager.isSubscribedToRoom(roomId)
                try await pushManager.toggleRoomSubscription(roomId: roomId)
                if !wasSubscribed, let hint = pushManager.lockScreenNotificationHint {
                    roomNotificationError = hint
                    shouldOpenNotificationSettings = true
                }
            } catch {
                roomNotificationError = error.localizedDescription
            }
        }
    }

    func refreshExploreData(force: Bool = true) async {
        guard !isLoading, !isLoadingMore else { return }
        if !force, let cached: CachedData = AppMemoryCache.shared.value(forKey: cacheKey, maxAge: cacheTTL), !cached.posts.isEmpty {
            posts = cached.posts
            categories = cached.categories
            pagination = cached.pagination
            errorMessage = nil
            return
        }
        isLoading = true
        errorMessage = nil
        loadMoreError = nil
        defer { isLoading = false }
        do {
            let response = try await roomService.fetchExplore(page: 1, limit: limit)
            var seen = Set<String>()
            posts = makePosts(response.rooms).filter { seen.insert($0.roomId).inserted }
            pagination = response.pagination
            cacheCurrentData()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func loadNextPage() async {
        guard !isLoading, !isLoadingMore, hasMorePages, let current = pagination else { return }
        isLoadingMore = true
        loadMoreError = nil
        defer { isLoadingMore = false }
        do {
            let response = try await roomService.fetchExplore(page: current.page + 1, limit: current.limit)
            guard let info = response.pagination, info.page == current.page + 1 else {
                throw NetworkError.serverError(message: "Sayfalama bilgisi doğrulanamadı.")
            }
            var seen = Set(posts.map(\.roomId))
            posts.append(contentsOf: makePosts(response.rooms).filter { seen.insert($0.roomId).inserted })
            pagination = info
            cacheCurrentData()
        } catch {
            loadMoreError = error.localizedDescription
        }
    }

    private func makePosts(_ apiRooms: [RoomResponse]) -> [DiscoverPost] {
        return apiRooms.map { apiRoom in
                    let creatorUsername = !apiRoom.host.username.isEmpty ? "@" + apiRoom.host.username : "@unknown"
                    let creatorAvatar = apiRoom.host.profileAvatar ?? ""
                    let roomImage = apiRoom.coverImage ?? apiRoom.image ?? ""
                    let scheduledDate = apiRoom.date.flatMap {
                        iso8601Formatter.date(from: $0) ?? fallbackISO8601Formatter.date(from: $0)
                    }
                    let scheduledText = scheduledDate.map(scheduleDateFormatter.string(from:)) ?? ""

                    let viewers = 0

                    return DiscoverPost(
                        roomId: apiRoom._id,
                        creatorUserId: apiRoom.host._id,
                        imageName: "sample_match_1",
                        roomImage: roomImage,
                        title: apiRoom.title,
                        creatorName: apiRoom.host.fullName,
                        creatorUsername: creatorUsername,
                        creatorImageName: creatorAvatar,
                        viewersCount: viewers,
                        status: apiRoom.status,
                        scheduledText: scheduledText,
                        isVerified: true,
                        categoryId: apiRoom.category?._id,
                        categoryName: apiRoom.category?.name
                    )
                }
    }

    private func cacheCurrentData() {
        AppMemoryCache.shared.set(
            CachedData(pagination: pagination, posts: posts, categories: categories),
            forKey: cacheKey
        )
    }

    private func normalizeCategoryName(_ value: String) -> String {
        value.trimmingCharacters(in: .whitespacesAndNewlines)
            .folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
    }

    private func postMatchesCategory(_ post: DiscoverPost, category: Category) -> Bool {
        if let categoryId = post.categoryId, !categoryId.isEmpty {
            return categoryId == category.id
        }

        return normalizeCategoryName(post.categoryName ?? "") == normalizeCategoryName(category.name)
    }
}
