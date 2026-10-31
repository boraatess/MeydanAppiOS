import Foundation

@main
struct ProfileBroadcastOrderTests {
    static func main() {
        func room(_ id: String, live: Bool = false, date: TimeInterval) -> ScheduledBroadcast {
            ScheduledBroadcast(id: id, isLive: live, title: id, date: "", time: "", imageURL: "",
                               scheduledDate: Date(timeIntervalSince1970: date))
        }
        let planned = room("planned", date: 10)
        var started = room("started", date: 30)
        let live = room("live", live: true, date: 20)
        precondition(ScheduledBroadcast.orderedForProfile([started, planned, live]).map(\.id) == ["live", "planned", "started"])
        started.isLive = true
        precondition(ScheduledBroadcast.orderedForProfile([planned, started, live]).map(\.id) == ["live", "started", "planned"])
        let tie = room("a", date: 10)
        precondition(ScheduledBroadcast.orderedForProfile([planned, tie]).map(\.id) == ["a", "planned"])
        precondition(ScheduledBroadcast.orderedForProfile([]).isEmpty)
        print("Profile broadcast ordering checks passed.")
    }
}
