import Foundation

// MARK: - Live

struct LiveCheckinService: CheckinService {
    private let api = FamilyAPI()

    func todaySnapshot() async throws -> TodaySnapshot {
        try await api.snapshot()
    }

    func weekResults(parentId: UUID?, timezone: String) async throws -> [WeekDayResult] {
        try await api.week(parentId: parentId).map { mark in
            switch mark {
            case "ok": .ok
            case "not_ok": .alert
            case "missed": .missed
            case "today": .pending
            default: .blank
            }
        }
    }
}
