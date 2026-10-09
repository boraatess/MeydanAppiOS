import Foundation

enum ConnectivityStatus: Equatable {
    case checking
    case connected
    case offline
    case unreachable
}

/// A network route alone does not prove that the app can reach the internet.
struct ConnectivityState {
    private(set) var status: ConnectivityStatus = .checking
    private(set) var hasNetworkPath = false
    private(set) var consecutiveFailures = 0

    mutating func updatePath(isAvailable: Bool) {
        hasNetworkPath = isAvailable
        consecutiveFailures = 0
        if !isAvailable { status = .offline }
        // Keep an existing warning visible until the reachability check succeeds.
    }

    mutating func recordProbe(didReceiveResponse: Bool) {
        guard hasNetworkPath else { return }
        if didReceiveResponse {
            consecutiveFailures = 0
            status = .connected
        } else {
            consecutiveFailures += 1
            if consecutiveFailures >= 2 { status = .unreachable }
        }
    }
}
