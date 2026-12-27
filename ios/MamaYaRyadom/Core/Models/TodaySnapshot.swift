import Foundation

// MARK: - Today Snapshot

struct TodaySnapshot: Sendable {
    struct Evening: Sendable, Equatable {
        var isOk: Bool
        var at: Date?
    }

    struct Reached: Sendable, Equatable {
        var name: String
        var at: Date
        var mine: Bool
    }

    var parent: Parent
    var status: DayStatus
    var streak: Int
    var isWaitingParent = false
    var inviteCode: String?
    var medsTaken = 0
    var medsTotal = 0
    struct UpcomingDate: Sendable, Equatable {
        var title: String
        var daysLeft: Int
    }

    var evening: Evening?
    var reached: Reached?
    var myName: String?
    var upcomingDate: UpcomingDate?
    var day: ParentDay?
    var others: [TodaySnapshot] = []

    var everyone: [TodaySnapshot] {
        [withOthers([])] + others
    }

    func withOthers(_ others: [TodaySnapshot]) -> TodaySnapshot {
        var copy = self
        copy.others = others
        return copy
    }

    func moved(to now: Date) -> TodaySnapshot {
        guard let day else { return self }
        var copy = self
        copy.status = status.moved(by: day, to: now)
        if day.daysPassed(at: now) > 0 {
            copy.medsTaken = 0
            copy.evening = nil
            copy.reached = nil
        }
        return copy
    }
}
