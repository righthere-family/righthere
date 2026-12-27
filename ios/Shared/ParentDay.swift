import Foundation

// MARK: - Parent Day

struct ParentDay: Sendable {
    let state: DayState

    private let timeZone: TimeZone
    private let checkinMinutes: Int
    private let windowMinutes: Int
    private let deadline: Date?
    private let isBlocked: Bool
    private let pauseEnd: Int?
    private let knownDay: Int?
    private let receivedAt: Date?

    init(
        state: String,
        botState: String?,
        timezone: String,
        checkinTime: String,
        windowMinutes: Int,
        deadline: Date?,
        pausedUntil: String?,
        lastDay: String?,
        receivedAt: Date?
    ) {
        let state = DayState(rawValue: state) ?? .stillMorning
        let zone = TimeZone(identifier: timezone) ?? .current
        let clock = checkinTime.split(separator: ":").compactMap { Int($0) }
        self.state = state
        timeZone = zone
        checkinMinutes = (clock.first ?? 0) * 60 + (clock.dropFirst().first ?? 0)
        self.windowMinutes = windowMinutes
        self.deadline = deadline
        isBlocked = state == .blocked || botState == "blocked"
        pauseEnd = state == .paused || botState == "paused" ? pausedUntil.flatMap(Self.number) : nil
        knownDay = lastDay.flatMap(Self.number) ?? receivedAt.map { Self.number(of: $0, in: zone) }
        self.receivedAt = receivedAt
    }
}

// MARK: - State

extension ParentDay {
    func state(at now: Date) -> DayState {
        if let silentFrom, now >= silentFrom { return .noData }
        let today = Self.number(of: now, in: timeZone)
        switch state {
        case .waitingParent, .archived, .blocked, .noData:
            return state
        case .paused:
            guard let pauseEnd, today > pauseEnd else { return .paused }
            return .stillMorning
        case .ok, .notOk, .quiet, .reminded, .stillMorning:
            guard let knownDay else { return .noData }
            guard today > knownDay else { return state }
            if let pauseEnd, today <= pauseEnd { return .paused }
            return isBlocked ? .blocked : .stillMorning
        }
    }

    func changes(after now: Date, days: Int = 7) -> [Date] {
        let today = Self.number(of: now, in: timeZone)
        let midnights = (1...days).map { moment(day: today + $0) }
        let horizon = midnights[days - 1]
        let silence = silentFrom.map { [$0] } ?? []
        return (midnights + silence).filter { $0 > now && $0 <= horizon }.sorted()
    }

    private var silentFrom: Date? {
        switch state {
        case .waitingParent, .archived, .blocked, .noData:
            return nil
        case .paused:
            return pauseEnd.map { answerTime(on: $0 + 1) }
        case .ok, .notOk, .quiet, .reminded, .stillMorning:
            guard let knownDay, !isBlocked else { return nil }
            if state == .reminded || state == .stillMorning {
                let end = deadline ?? answerTime(on: knownDay)
                if (receivedAt ?? moment(day: knownDay)) < end { return end }
            }
            return answerTime(on: max(knownDay, pauseEnd ?? knownDay) + 1)
        }
    }
}

// MARK: - Days

extension ParentDay {
    var pausedUntil: Date? {
        pauseEnd.map { Date(timeIntervalSince1970: Double($0) * 86_400) }
    }

    func daysPassed(at now: Date) -> Int {
        guard let knownDay else { return 0 }
        return max(0, Self.number(of: now, in: timeZone) - knownDay)
    }

    func checkin(at now: Date) -> Date {
        moment(day: Self.number(of: now, in: timeZone), minutes: checkinMinutes)
    }

    func date(daysAgo: Int, at now: Date) -> String {
        Date(timeIntervalSince1970: Double(Self.number(of: now, in: timeZone) - daysAgo) * 86_400)
            .formatted(.iso8601.year().month().day())
    }

    func week<Mark: Equatable>(_ marks: [Mark], at now: Date, pending: Mark, unknown: Mark) -> [Mark] {
        let shift = min(daysPassed(at: now), marks.count)
        guard shift > 0 else { return marks }
        let known = marks.dropFirst(shift).map { $0 == pending ? unknown : $0 }
        return known + Array(repeating: unknown, count: shift - 1) + [pending]
    }
}

// MARK: - Clock

private extension ParentDay {
    static func number(_ day: String) -> Int? {
        (try? Date("\(day)T00:00:00Z", strategy: .iso8601)).map { Int($0.timeIntervalSince1970 / 86_400) }
    }

    static func number(of date: Date, in zone: TimeZone) -> Int {
        let local = date.timeIntervalSince1970 + Double(zone.secondsFromGMT(for: date))
        return Int((local / 86_400).rounded(.down))
    }

    func answerTime(on day: Int) -> Date {
        moment(day: day, minutes: checkinMinutes + windowMinutes)
    }

    func moment(day: Int, minutes: Int = 0) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        let wall = Date(timeIntervalSince1970: Double(day) * 86_400 + Double(minutes) * 60)
        let parts = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: wall)
        calendar.timeZone = timeZone
        return calendar.date(from: parts) ?? wall
    }
}
