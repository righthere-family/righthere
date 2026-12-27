import Foundation

// MARK: - Widget Snapshot

struct WidgetSnapshot: Decodable, Sendable {
    let parent: ParentInfo
    let status: StatusInfo
    let streak: Int
    let week: [WeekDay]?
    let parents: [Member]?

    struct Member: Decodable, Sendable {
        let parent: ParentInfo
        let status: StatusInfo
        let streak: Int?
        let week: [WeekDay]?
    }

    var members: [Member] {
        parents ?? [Member(parent: parent, status: status, streak: streak, week: week)]
    }

    func member(id: String?) -> Member {
        members.first { $0.parent.id == id } ?? members[0]
    }

    struct WeekDay: Decodable, Sendable {
        let date: String
        let mark: String
    }

    struct ParentInfo: Decodable, Sendable {
        let id: String
        let displayName: String
        let city: String?
        let timezone: String
        let checkinTime: String
        let windowMin: Int
        let botState: String?
        let pausedUntil: String?
    }

    struct StatusInfo: Decodable, Sendable {
        let state: String
        let at: Date?
        let quote: String?
        let deadline: Date?
        let until: String?
    }

    static func decode(_ data: Data) -> WidgetSnapshot? {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(WidgetSnapshot?.self, from: data) ?? nil
    }
}

// MARK: - Moment

extension WidgetSnapshot {
    func moved(to now: Date, receivedAt: Date?) -> WidgetSnapshot {
        WidgetSnapshot(
            parent: parent,
            status: status,
            streak: streak,
            week: week,
            parents: members.map { $0.moved(to: now, receivedAt: receivedAt) }
        )
    }

    func changes(after now: Date, receivedAt: Date?) -> [Date] {
        Set(members.flatMap { $0.day(receivedAt: receivedAt).changes(after: now) }).sorted()
    }
}

extension WidgetSnapshot.Member {
    func day(receivedAt: Date?) -> ParentDay {
        ParentDay(
            state: status.state,
            botState: parent.botState,
            timezone: parent.timezone,
            checkinTime: parent.checkinTime,
            windowMinutes: parent.windowMin,
            deadline: status.deadline,
            pausedUntil: status.until ?? parent.pausedUntil,
            lastDay: week?.last?.date,
            receivedAt: receivedAt
        )
    }

    func moved(to now: Date, receivedAt: Date?) -> WidgetSnapshot.Member {
        let day = day(receivedAt: receivedAt)
        let state = day.state(at: now)
        return WidgetSnapshot.Member(
            parent: parent,
            status: state == day.state ? status : WidgetSnapshot.StatusInfo(state: state),
            streak: streak,
            week: week.map { moved($0, by: day, to: now) }
        )
    }

    private func moved(_ week: [WidgetSnapshot.WeekDay], by day: ParentDay, to now: Date) -> [WidgetSnapshot.WeekDay] {
        guard day.daysPassed(at: now) > 0 else { return week }
        let marks = day.week(week.map(\.mark), at: now, pending: "pending", unknown: "none")
        return marks.enumerated().map { index, mark in
            WidgetSnapshot.WeekDay(date: day.date(daysAgo: marks.count - 1 - index, at: now), mark: mark)
        }
    }
}

private extension WidgetSnapshot.StatusInfo {
    init(state: DayState) {
        self.init(state: state.rawValue, at: nil, quote: nil, deadline: nil, until: nil)
    }
}
