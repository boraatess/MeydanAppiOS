import Foundation

@MainActor
class ProfileViewModel: ObservableObject {
    
    struct CachedData {
        let userProfile: UserProfile?
        let scheduledBroadcasts: [ScheduledBroadcast]
        let userID: String
    }
    
    @Published var userProfile: UserProfile? = .placeholder
    @Published var scheduledBroadcasts: [ScheduledBroadcast] = []
    @Published var userID = ""
    @Published var shareURL: URL? = nil
    @Published var showShareSheet = false
    @Published var isStartingRoom = false
    @Published var startRoomErrorMessage: String? = nil
    @Published var isDeletingRoom = false
    @Published var deleteRoomErrorMessage: String? = nil
    private let cacheKey = "profile.currentUser"
    private let cacheTTL: TimeInterval = 120

    func fetchShareURL(username: String) {
        Task {
            do {
                let response = try await UserService.shared.fetchUserShareURL(username: username)
                if let urlString = response.resolvedURL, let url = URL(string: urlString) {
                    self.shareURL = url
                    self.showShareSheet = true
                } else {
                    // Fallback: API URL'i direkt kullan
                    let fallback = AppConfig.apiBaseURL + "/user/share/\(username)"
                    self.shareURL = URL(string: fallback)
                    self.showShareSheet = true
                }
            } catch {
                print("DEBUG: Share URL alınamadı: \(error.localizedDescription)")
                // Fallback olarak yine de share sheet aç
                let fallback = AppConfig.apiBaseURL + "/user/share/\(username)"
                self.shareURL = URL(string: fallback)
                self.showShareSheet = true
            }
        }
    }

    func fetchRoomShareURL(roomId: String) {
        Task {
            do {
                let response = try await RoomService.shared.fetchRoomShareURL(id: roomId)
                if let urlString = response.resolvedURL, let url = URL(string: urlString) {
                    self.shareURL = url
                    self.showShareSheet = true
                }
            } catch {
                print("DEBUG: Room share URL alınamadı: \(error.localizedDescription)")
            }
        }
    }

    func onAppear() async {
        await fetchData(force: false)
    }

    func applyPersonalInfoUpdate(name: String, username: String, bio: String, avatar: String) {
        guard let currentProfile = userProfile else { return }
        let formattedUsername = Self.formattedUsername(username)
        userProfile = UserProfile(
            id: currentProfile.id,
            name: name,
            username: formattedUsername,
            bio: bio,
            streamCount: currentProfile.streamCount,
            followersCount: currentProfile.followersCount,
            followingCount: currentProfile.followingCount,
            profileImageURL: avatar,
            email: currentProfile.email,
            authProvider: currentProfile.authProvider
        )
        scheduledBroadcasts = scheduledBroadcasts.map { broadcast in
            ScheduledBroadcast(
                id: broadcast.id,
                lifecycleStatus: broadcast.lifecycleStatus,
                title: broadcast.title,
                date: broadcast.date,
                time: broadcast.time,
                imageURL: broadcast.imageURL,
                scheduledDate: broadcast.scheduledDate,
                categoryId: broadcast.categoryId,
                categoryName: broadcast.categoryName,
                fullName: name,
                username: formattedUsername,
                profileImageURL: avatar
            )
        }
        cacheCurrentData()
    }

    func startRoom(id: String) async -> Bool {
        guard !isStartingRoom, !isDeletingRoom else { return false }
        let roomId = id.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !roomId.isEmpty else {
            startRoomErrorMessage = "Oda ID bulunamadı."
            return false
        }

        isStartingRoom = true
        startRoomErrorMessage = nil
        defer { isStartingRoom = false }

        do {
            let room = try await RoomService.shared.fetchRoom(id: roomId)
            // Live rooms can be reopened without sending another start request.
            if room.status == 1 {
                markRoomLive(id: roomId)
                return true
            }
            guard room.status == 0 else {
                startRoomErrorMessage = "Bu yayın artık başlatılamıyor. Lütfen yayın listesini yenileyin."
                return false
            }
            _ = try await RoomService.shared.startRoom(id: roomId)
            markRoomLive(id: roomId)
            return true
        } catch {
            startRoomErrorMessage = error.localizedDescription
            print("DEBUG: Yayın başlatılırken hata oluştu: \(error.localizedDescription)")
            return false
        }
    }

    private func markRoomLive(id: String) {
        if let index = scheduledBroadcasts.firstIndex(where: { $0.id == id }) {
            scheduledBroadcasts[index].lifecycleStatus = .live
            scheduledBroadcasts = ScheduledBroadcast.orderedForProfile(scheduledBroadcasts)
        }
        AppMemoryCache.shared.removeValue(forKey: cacheKey)
    }

    func deleteRoom(id: String) async -> Bool {
        guard !isDeletingRoom, !isStartingRoom else { return false }
        let roomId = id.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !roomId.isEmpty else {
            deleteRoomErrorMessage = "Oda ID bulunamadı."
            return false
        }

        isDeletingRoom = true
        deleteRoomErrorMessage = nil
        defer { isDeletingRoom = false }

        do {
            _ = try await RoomService.shared.deleteRoom(id: roomId)
            AppMemoryCache.shared.removeValue(forKey: cacheKey)
            await fetchData(force: true)
            return true
        } catch {
            deleteRoomErrorMessage = error.localizedDescription
            print("DEBUG: Yayın silinirken hata oluştu: \(error.localizedDescription)")
            return false
        }
    }

    func fetchData(force: Bool = false) async {
        if !force,
           let cached: CachedData = AppMemoryCache.shared.value(forKey: cacheKey, maxAge: cacheTTL) {
            apply(cached)
            return
        }

        do {
            let response = try await AuthService.shared.getMe()
            let user = response.user
            
            guard let resolvedUserId = user.resolvedId, !resolvedUserId.isEmpty else {
                print("Profil kullanıcı ID bilgisi bulunamadı.")
                return
            }

            self.userID = resolvedUserId
            
            self.userProfile = UserProfile(
                id: resolvedUserId,
                name: user.fullName ?? "İsimsiz Kullanıcı",
                username: Self.formattedUsername(user.username ?? "user"),
                bio: user.profile?.bio ?? "Henüz bir biyografi eklemedin.",
                streamCount: userProfile?.id == resolvedUserId ? (userProfile?.streamCount ?? 0) : 0,
                followersCount: user.followersCount ?? user.profile?.followers?.count ?? 0,
                followingCount: user.followingCount ?? user.profile?.following?.count ?? 0,
                profileImageURL: user.profile?.avatar ?? "",
                email: user.email ?? "",
                authProvider: user.authProvider
            )

            await fetchUserRooms(with: resolvedUserId)
            cacheCurrentData()
            
        } catch {
            print("Profil verileri alınırken hata: \(error.localizedDescription)")
            // Hata durumunda mock veriye düşülebilir
        }
    }
    
    func fetchUserRooms(with id: String) async {
        
        do {
            let response = try await RoomService.shared.fetchRooms(forUserId: id)
            applyUserRooms(response.rooms)
            print("user rooms: \(response)")
            
        }
        catch {
            print(error.localizedDescription)
            
        }
    }

    private func applyUserRooms(_ rooms: [RoomResponse]) {
        scheduledBroadcasts = rooms
            .filter { $0.lifecycleStatus != .unknown }
	            .map { room in
	                let scheduledDate = parsedDate(from: room.date) ?? Date()
	                let username = room.host.username.isEmpty ? userProfile?.username ?? "" : room.host.username
	                let avatar = room.host.profileAvatar ?? userProfile?.profileImageURL ?? ""
	                return ScheduledBroadcast(
	                    id: room._id,
	                    lifecycleStatus: room.lifecycleStatus,
	                    title: room.title,
	                    date: formattedDate(from: room.date),
	                    time: formattedTime(from: room.date),
	                    imageURL: room.image?.isEmpty == false ? room.image! : "onboarding1",
	                    scheduledDate: scheduledDate,
	                    categoryId: room.category?._id,
	                    categoryName: room.category?.name,
	                    fullName: room.host.fullName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? userProfile?.name ?? "" : room.host.fullName,
	                    username: username,
	                    profileImageURL: avatar
	                )
	            }

        scheduledBroadcasts = ScheduledBroadcast.orderedForProfile(scheduledBroadcasts)

        if let profile = userProfile {
            userProfile = UserProfile(
                id: profile.id,
                name: profile.name,
                username: Self.formattedUsername(profile.username),
                bio: profile.bio,
                streamCount: rooms.count,
                followersCount: profile.followersCount,
                followingCount: profile.followingCount,
                profileImageURL: profile.profileImageURL,
                email: profile.email,
                authProvider: profile.authProvider
            )
        }
    }

    private func cacheCurrentData() {
        AppMemoryCache.shared.set(
            CachedData(
                userProfile: userProfile,
                scheduledBroadcasts: scheduledBroadcasts,
                userID: userID
            ),
            forKey: cacheKey
        )
    }

    private func apply(_ cached: CachedData) {
        userProfile = cached.userProfile
        scheduledBroadcasts = cached.scheduledBroadcasts
        userID = cached.userID
    }

    private func formattedDate(from dateString: String?) -> String {
        guard let date = parsedDate(from: dateString) else {
            return "-"
        }

        return Self.dateFormatter.string(from: date)
    }

    private func formattedTime(from dateString: String?) -> String {
        guard let date = parsedDate(from: dateString) else {
            return "-"
        }

        return Self.timeFormatter.string(from: date)
    }

    private static func formattedUsername(_ value: String) -> String {
        value.hasPrefix("@") ? value : "@\(value)"
    }


    private func parsedDate(from dateString: String?) -> Date? {
        guard let dateString else { return nil }

        return Self.iso8601WithFractionalSecondsFormatter.date(from: dateString)
            ?? Self.iso8601Formatter.date(from: dateString)
    }

    private static let iso8601WithFractionalSecondsFormatter: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()

    private static let iso8601Formatter: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter
    }()

    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "tr_TR")
        formatter.dateFormat = "dd.MM.yyyy"
        return formatter
    }()

    private static let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "tr_TR")
        formatter.dateFormat = "HH:mm"
        return formatter
    }()
    
}
