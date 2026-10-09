import Foundation

@main
struct ConnectivityStateTests {
    static func main() {
        var state = ConnectivityState()
        assert(state.status == .checking)
        state.updatePath(isAvailable: false)
        assert(state.status == .offline)
        state.recordProbe(didReceiveResponse: true)
        assert(state.status == .offline, "A stale probe must not override a disconnected path")
        state.updatePath(isAvailable: true)
        assert(state.status == .offline, "Keep the warning until connectivity is confirmed")
        state.recordProbe(didReceiveResponse: true)
        assert(state.status == .connected)
        state.recordProbe(didReceiveResponse: false)
        assert(state.status == .connected, "A single timeout should not flash a warning")
        state.recordProbe(didReceiveResponse: false)
        assert(state.status == .unreachable)
        state.recordProbe(didReceiveResponse: true)
        assert(state.status == .connected)
        state.recordProbe(didReceiveResponse: false)
        state.updatePath(isAvailable: false)
        state.updatePath(isAvailable: true)
        state.recordProbe(didReceiveResponse: false)
        assert(state.status == .offline, "Changing network must reset the failure count")
        state.recordProbe(didReceiveResponse: false)
        assert(state.status == .unreachable)
        print("Connectivity state tests passed")
    }
}
