import Foundation

// MARK: - Day Status

enum DayStatus: Equatable, Sendable {
    case ok(at: Date)
    case stillMorning(usualBy: Date?)
    case reminded(at: Date, deadline: Date)
    case quiet(since: Date?, signal: Signal?)
    case notOk(kind: NotOkKind, quote: String?)
    case paused(until: Date, reason: String?)
    case blocked
    case archived
    case noData
}

// MARK: - Moment

extension DayStatus {
    func moved(by day: ParentDay, to now: Date) -> DayStatus {
        let state = day.state(at: now)
        guard state != day.state || day.daysPassed(at: now) > 0 else { return self }
        return switch state {
        case .stillMorning: .stillMorning(usualBy: day.checkin(at: now))
        case .paused: day.pausedUntil.map { .paused(until: $0, reason: nil) } ?? self
        case .blocked: .blocked
        case .noData: .noData
        case .ok, .notOk, .quiet, .reminded, .archived, .waitingParent: self
        }
    }
}

// MARK: - Signal

extension DayStatus {
    struct Signal: Equatable, Sendable {
        enum Kind: String, Sendable {
            case text
            case voice
            case photo
            case med
        }

        let kind: Kind
        let at: Date
    }
}

// MARK: - Not OK Kind

extension DayStatus {
    enum NotOkKind: String, Codable, Sendable {
        case health
        case mood
        case justDay = "just_day"
        case callMe = "call_me"
        case unspecified = "private"
    }
}
