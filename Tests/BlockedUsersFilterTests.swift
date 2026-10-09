import Foundation

@main
struct BlockedUsersFilterTests {
    static func main() {
        var filter = BlockedUsersFilter()
        filter.replaceServerUsers([("blocked", "@Alice"), ("second", "bob")])
        assert(filter.contains(userId: "blocked"))
        assert(filter.contains(userId: nil, username: " ALICE "))
        assert(!filter.contains(userId: "other", username: "alice"), "Stable IDs take precedence over usernames")
        assert(!filter.contains(userId: nil, username: nil))
        filter.setBlocked(false, userId: "blocked")
        assert(!filter.contains(userId: "blocked"))
        assert(!filter.contains(userId: nil, username: "alice"))
        filter.replaceServerUsers([("blocked", "Alice")])
        assert(!filter.contains(userId: "blocked"), "Stale fetch must not undo successful unblock")
        filter.setBlocked(true, userId: "new", username: "@Charlie")
        filter.replaceServerUsers([])
        assert(filter.contains(userId: "new"), "In-flight fetch must not undo successful block")
        assert(filter.contains(userId: nil, username: "CHARLIE"))
        assert(!filter.contains(userId: "second"))
        let messages = ["new", "allowed", "blocked"]
        assert(messages.filter { !filter.contains(userId: $0) } == ["allowed", "blocked"])
        filter.setBlocked(false, userId: "new")
        assert(messages.filter { !filter.contains(userId: $0) } == messages)
        filter = BlockedUsersFilter()
        assert(!filter.contains(userId: "new"))
        print("Blocked user filtering tests passed")
    }
}
