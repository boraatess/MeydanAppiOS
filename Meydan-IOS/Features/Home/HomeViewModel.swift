import Foundation

// MARK: - ViewModel
@MainActor
class HomeViewModel: ObservableObject {
    private struct CachedData {
        let pagination: RoomFeedPagination?
        let categories: [Category]
        let popularRooms: [Room]
        let filteredRooms: [Room]
    }

    // Header
    @Published var searchText: String = ""
    
    // Data Listeleri
    @Published var categories: [Category] = []
    @Published var selectedCategory: Category? = nil
    @Published var filteredRooms: [Room] = []
    @Published var popularRooms: [Room] = []
    
    @Published private(set) var isLoadingMore = false
    @Published private(set) var pagination: RoomFeedPagination?
    @Published var loadMoreError: String?
    var hasMorePages: Bool { pagination.map { $0.page < $0.totalPages } ?? false }

    // Durum Yönetimi
    @Published var isLoading: Bool = false
    @Published var errorMessage: String? = nil
    @Published var shareURL: URL? = nil
    @Published var showShareSheet = false
    @Published var roomNotificationError: String?
    @Published var shouldOpenNotificationSettings = false
    
    func fetchShareURL(roomId: String) {
        Task {
            do {
                let response = try await RoomService.shared.fetchRoomShareURL(id: roomId)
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
    
    // Rate limiting
    private var lastFetchAt: Date? = nil
    private let minimumRefreshInterval: TimeInterval = 60 // seconds
    private let cacheKey = "home.data"
    private let cacheTTL: TimeInterval = 120
    
    private let roomService: RoomServiceProtocol = RoomService.shared
    private let hobbiesService: HobbiesServiceProtocol = HobbiesService(baseURL: AppConfig.apiBaseURL)
    
    init() {
                
        Task { @MainActor in
            await fetchHomePageData(force: true)
        }
    }
    
    func fetchHomePageData(force: Bool = false) async {
        guard !isLoading, !isLoadingMore else { return }
        if !force,
           let cached: CachedData = AppMemoryCache.shared.value(forKey: cacheKey, maxAge: cacheTTL) {
            pagination = cached.pagination
            categories = cached.categories
            popularRooms = cached.popularRooms
            filteredRooms = selectedCategory.map { category in popularRooms.filter { roomMatchesCategory($0, category: category) } } ?? popularRooms
            errorMessage = nil
            return
        }

        // Throttle: avoid frequent refresh within minimumRefreshInterval
        if !force, let last = lastFetchAt, Date().timeIntervalSince(last) < minimumRefreshInterval {
            return
        }
        isLoading = true
        loadMoreError = nil
        errorMessage = nil

        // Show skeleton placeholders until API response arrives
        if popularRooms.isEmpty { self.popularRooms = Self.makeSkeletonRooms(count: 6) }

        // Fetch categories from Hobbies API
        do {
            let hobbiesResponse = try await hobbiesService.fetchAllHobbies()
            self.categories = hobbiesResponse.hobbies.map { Category(id: $0._id, name: $0.name) }
            
        } catch {
            print("Kategoriler alınırken hata: \(error.localizedDescription)")
        }

        // Fetch rooms from API
        do {
            let page = try await roomService.fetchHomePage(page: 1, limit: 20)
            pagination = page.pagination
            var seen = Set<String>()
            let apiRooms = page.rooms.filter { seen.insert($0.roomId).inserted }
            self.popularRooms = apiRooms
            self.filteredRooms = selectedCategory.map { category in apiRooms.filter { roomMatchesCategory($0, category: category) } } ?? apiRooms
            AppMemoryCache.shared.set(
                CachedData(pagination: pagination, categories: categories, popularRooms: popularRooms, filteredRooms: filteredRooms),
                forKey: cacheKey
            )
            print("API rooms : \(apiRooms)" )
            
            
        } catch {
            self.popularRooms = []
            self.filteredRooms = []
            self.errorMessage = error.localizedDescription
        }

        isLoading = false
        lastFetchAt = Date()
        
    }

    func loadNextPage() async {
        guard !isLoading, !isLoadingMore, hasMorePages, let current = pagination else { return }
        isLoadingMore = true
        loadMoreError = nil
        defer { isLoadingMore = false }
        do {
            let next = try await roomService.fetchHomePage(page: current.page + 1, limit: current.limit)
            guard let info = next.pagination, info.page == current.page + 1 else {
                throw NetworkError.serverError(message: "Sayfalama bilgisi doğrulanamadı.")
            }
            var seen = Set(popularRooms.map(\.roomId))
            popularRooms.append(contentsOf: next.rooms.filter { seen.insert($0.roomId).inserted })
            pagination = info
            filteredRooms = selectedCategory.map { category in popularRooms.filter { roomMatchesCategory($0, category: category) } } ?? popularRooms
            AppMemoryCache.shared.set(CachedData(pagination: pagination, categories: categories, popularRooms: popularRooms, filteredRooms: filteredRooms), forKey: cacheKey)
        } catch {
            loadMoreError = error.localizedDescription
        }
    }

    // Kullanıcı bir kategoriyi seçtiğinde
    func toggleCategory(_ category: Category) {
        if selectedCategory?.id == category.id {
            selectedCategory = nil
            filteredRooms = popularRooms
        } else {
            selectedCategory = category
            filteredRooms = popularRooms.filter { roomMatchesCategory($0, category: category) }
        }
    }

    private func roomMatchesCategory(_ room: Room, category: Category) -> Bool {
        if let categoryId = room.categoryId, !categoryId.isEmpty {
            return categoryId == category.id
        }

        return normalizeCategoryName(room.categoryName ?? "") == normalizeCategoryName(category.name)
    }

    private func normalizeCategoryName(_ value: String) -> String {
        value.trimmingCharacters(in: .whitespacesAndNewlines)
            .folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
    }
    
    // Kullanıcı bir odaya katılmak istediğinde
    func joinRoom(room: Room) {
        print("\(room.title) odasına katılma isteği alındı.")
        // TODO: Odaya katılma API isteği
    }
    
    /*             .init(imageName: "sample_gaddar", title: "Gaddar Final Bölümü", creatorName: "@gaddardizi", creatorImageName: "person.crop.circle.fill", viewersCount: 119),
     
     .init(imageName: "sample_match_1", title: "Türkiye - İspanya Maçı", creatorName: "@sporvideolari", creatorImageName: "person.crop.circle.fill", viewersCount: 1271),
    
     .init(imageName: "sample_masterchef", title: "Masterchef All Star", creatorName: "@masterchefturkiye", creatorImageName: "person.crop.circle.fill", viewersCount: 542),
     .init(imageName: "sample_survivor", title: "Survivor All Star", creatorName: "@survivor", creatorImageName: "person.crop.circle.fill", viewersCount: 14530),

     */
    
    private static func makeSkeletonRooms(count: Int) -> [Room] {
        guard count > 0 else { return [] }
        return (0..<count).map { _ in
            Room(
                roomId: "",
                title: " ",
                imageUrl: "photo.artframe",
                viewersCount: 0,
                creatorName: " ",
                creatorImageName: "person.crop.circle.fill",
                isLive: false,
                scheduledDate: nil,
                scheduledText: "",
                categoryName: ""
            )
        }
    }
}
