import Foundation

@main
struct NotificationRoomStatusTests {
    static func main() throws {
        for type in ["LIVE", "INVITE"] {
            for status in [0, 1, 2, 3] {
                let json = """
                {"_id":"notification", "type":"\(type)", "room":{"_id":"room", "status":\(status)}}
                """
                let response = try JSONDecoder().decode(NotificationResponse.self, from: Data(json.utf8))
                var item = NotificationMapper.map(response)
                assert(item.buttonTitle == (status == 1 ? "Sohbete Katıl" : "Sohbet Sona Erdi"))
                assert(item.actionKind == (status == 1 ? .openRoom : .expiredRoom))

                item.updateRoomStatus(1)
                assert(item.buttonStyle == .active && item.actionKind == .openRoom)
                item.updateRoomStatus(2)
                assert(item.buttonTitle == "Sohbet Sona Erdi" && item.buttonStyle == .disabled)
                item.updateRoomStatus(0)
                assert(item.actionKind == .expiredRoom)
                item.updateRoomStatus(1)
                assert(item.buttonTitle == "Sohbete Katıl" && item.buttonStyle == .active)
            }
        }
        for (value, isLive) in [("LIVE", true), ("ENDED", false), ("PLANNED", false), ("UNKNOWN", false)] {
            let json = """
            {"_id":"named", "type":"LIVE", "room":{"_id":"room", "status":"\(value)"}}
            """
            let response = try JSONDecoder().decode(NotificationResponse.self, from: Data(json.utf8))
            assert(NotificationMapper.map(response).actionKind == (isLive ? .openRoom : .expiredRoom))
        }
        let follow = try JSONDecoder().decode(NotificationResponse.self, from: Data(#"{"_id":"follow", "type":"FOLLOW"}"#.utf8))
        var item = NotificationMapper.map(follow)
        item.updateRoomStatus(2)
        assert(item.buttonTitle == "Gözat" && item.actionKind == .openProfile)
        print("Notification room status tests passed")
    }
}
