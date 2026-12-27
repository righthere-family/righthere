import Foundation

// MARK: - Cached Snapshot

struct CachedSnapshot: Sendable {
    let data: Data
    let receivedAt: Date?

    var snapshot: WidgetSnapshot? {
        WidgetSnapshot.decode(data)
    }
}
