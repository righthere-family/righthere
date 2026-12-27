import Foundation

// MARK: - Day State

enum DayState: String, Sendable {
    case ok
    case notOk = "not_ok"
    case quiet
    case reminded
    case stillMorning = "still_morning"
    case paused
    case blocked
    case archived
    case waitingParent = "waiting_parent"
    case noData = "no_data"
}
