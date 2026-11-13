import Foundation

@main
struct APIResponseEnvelopeTests {
    static func main() throws {
        let decoder = JSONDecoder()
        for provider in ["google", "apple"] {
            let response = try decoder.decode(MeResponse.self, from: Data("{\"data\":{\"user\":{\"provider\":\"\(provider)\"}}}".utf8))
            precondition(response.user.authProvider == provider)
        }
        let legacyProvider = try decoder.decode(MeResponse.self, from: Data(#"{"user":{"authProvider":"google"}}"#.utf8))
        precondition(legacyProvider.user.authProvider == "google")
        let me = try decoder.decode(MeResponse.self, from: Data(#"{"success":true,"data":{"user":{"_id":"example-user","email_verified":true,"birthday":"2000-05-06T00:00:00.000Z","avatar":"avatar.jpg","bio":"Bio","hobbies":[],"followers_count":4,"following_count":2,"is_onboarded":false}}}"#.utf8))
        precondition(me.user.resolvedId == "example-user" && me.user.confirmed == true)
        precondition(me.user.profile?.avatar == "avatar.jpg" && me.user.profile?.bio == "Bio")
        precondition(me.user.profile?.hobbies == [] && me.user.followersCount == 4 && me.user.followingCount == 2)
        precondition(me.user.isOnboarded == false)
        let blocks = try decoder.decode(BlockedUsersResponse.self, from: Data(#"{"success":true,"data":{"total":0,"page":1,"limit":20,"totalPages":1,"blocked_users":[]}}"#.utf8))
        precondition(blocks.blockedUsers.isEmpty)
        let rooms = try decoder.decode(RoomsResponse.self, from: Data(#"{"success":true,"data":{"rooms":[],"pagination":{"page":1,"limit":20,"total":0,"totalPages":1}}}"#.utf8))
        precondition(rooms.rooms?.isEmpty == true)
        precondition(rooms.pagination?.page == 1 && rooms.pagination?.limit == 20)
        precondition(rooms.pagination?.totalPages == 1 && rooms.pagination?.total == 0)
        let nextPage = try decoder.decode(RoomsResponse.self, from: Data(#"{"data":{"rooms":[],"pagination":{"page":2,"limit":20,"total":45,"totalPages":3}}}"#.utf8))
        precondition(nextPage.pagination?.page == 2 && nextPage.pagination?.totalPages == 3)
        let room = try decoder.decode(RoomSingleResponse.self, from: Data(#"{"success":true,"data":{"room":{"_id":"room","host":{"_id":"host","fullName":"Example","username":"example","avatar":""},"title":"Live room","status":"LIVE"}}}"#.utf8))
        precondition(room.room._id == "room" && room.room.status == 1)
        let discover = try decoder.decode(RoomExploreResponse.self, from: Data(#"{"success":true,"data":{"rooms":[{"_id":"room","host":{"_id":"host","fullName":"Example","username":"example","avatar":"avatar.jpg"},"title":"Live room","coverImage":"portrait.jpg","croppedCoverImage":"landscape.jpg","status":"LIVE","details":[]}],"pagination":{"page":1,"limit":10,"total":1,"totalPages":1}}}"#.utf8))
        precondition(discover.rooms.count == 1 && discover.rooms[0].status == 1)
        precondition(discover.rooms[0].coverImage == "portrait.jpg" && discover.rooms[0].image == "landscape.jpg")
        precondition(discover.rooms[0].host.profileAvatar == "avatar.jpg" && discover.pagination?.total == 1)
        let emptyDiscover = try decoder.decode(RoomExploreResponse.self, from: Data(#"{"data":{"rooms":[]}}"#.utf8))
        precondition(emptyDiscover.rooms.isEmpty)
        let oldDiscover = try decoder.decode(RoomExploreResponse.self, from: Data(#"{"feed":{"trending":[],"forYou":[],"suggestedStreamers":[]},"currentPage":1}"#.utf8))
        precondition(oldDiscover.rooms.isEmpty && oldDiscover.currentPage == 1)
        let notifications = try decoder.decode(NotificationsListResponse.self, from: Data(#"{"success":true,"data":{"total":0,"unreadCount":0,"page":1,"limit":10,"totalPages":1,"notifications":[]}}"#.utf8))
        precondition(notifications.notifications.isEmpty && notifications.count == 0)
        precondition(notifications.unreadCount == 0 && notifications.page == 1 && notifications.limit == 10 && notifications.totalPages == 1)
        let oldNotifications = try decoder.decode(NotificationsListResponse.self, from: Data(#"{"count":0,"notifications":[]}"#.utf8))
        precondition(oldNotifications.notifications.isEmpty)
        do {
            _ = try decoder.decode(NotificationsListResponse.self, from: Data(#"{"data":{"total":0}}"#.utf8))
            fatalError("Missing notifications must not be silently empty")
        } catch is DecodingError { }
        let other = try decoder.decode(OtherUserResponse.self, from: Data(#"{"success":true,"data":{"user":{"_id":"other","fullName":"Example","username":"example","avatar":"avatar.jpg","bio":"Bio","followers_count":4,"following_count":3,"hobbies":[{"_id":"hobby","name":"spor"}],"is_me":false,"is_following":true,"is_follower":false,"is_blocked":false,"is_favorited":true}}}"#.utf8))
        precondition(other.user.resolvedId == "other" && other.isFollowing == true && other.isFavorite == true)
        precondition(other.isBlocked == false && other.isMe == false && other.isFollower == false)
        precondition(other.user.profile?.hobbies == ["hobby"] && other.user.followersCount == 4)
        let oldOther = try decoder.decode(OtherUserResponse.self, from: Data(#"{"status":"OK","user":{"_id":"old","profile":{"hobbies":["legacy"]}},"isFollowing":false,"isFavorite":true,"isBlocked":true}"#.utf8))
        precondition(oldOther.isBlocked == true && oldOther.user.profile?.hobbies == ["legacy"])
        let favorites = try decoder.decode(FavoriteStreamersResponse.self, from: Data(#"{"success":true,"data":{"total":1,"page":1,"limit":20,"totalPages":1,"streamers":[{"_id":"favorite-user","fullName":"Example","username":"example","avatar":"","isLive":true,"activeRoom":{"_id":"live-room","title":"Live title","coverImage":"https://example.com/cover.jpg"}}]}}"#.utf8))
        precondition(favorites.favorites.count == 1)
        precondition(favorites.favorites[0].id == "favorite-user" && favorites.favorites[0].isLive == true)
        precondition(favorites.favorites[0].liveRoom?.id == "live-room" && favorites.favorites[0].liveRoom?.title == "Live title")
        do {
            _ = try decoder.decode(FavoriteStreamersResponse.self, from: Data(#"{"data":{"streamers":"invalid"}}"#.utf8))
            fatalError("Malformed favorites must not silently become empty")
        } catch is DecodingError { }
        let legacy = try decoder.decode(MeResponse.self, from: Data(#"{"status":"OK","user":{"_id":"old","confirmed":true,"profile":{"avatar":"old.jpg","hobbies":["hobby"]}}}"#.utf8))
        precondition(legacy.user.confirmed == true && legacy.user.profile?.hobbies == ["hobby"])
        do {
            _ = try decoder.decode(BlockedUsersResponse.self, from: Data(#"{"success":true,"data":{}}"#.utf8))
            fatalError("Missing blocked list must not be treated as empty")
        } catch is DecodingError { }
        print("API response envelope and legacy compatibility checks passed.")
    }
}
