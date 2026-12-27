import Foundation

// MARK: - Shared Store

enum SharedStore {
    static let suiteName = "group.family.righthere.app"

    private static var defaults: UserDefaults? {
        UserDefaults(suiteName: suiteName)
    }

    static var supabaseURL: String {
        get { defaults?.string(forKey: "supabaseURL") ?? "" }
        set { defaults?.set(newValue, forKey: "supabaseURL") }
    }

    static var supabaseAnonKey: String {
        get { defaults?.string(forKey: "supabaseAnonKey") ?? "" }
        set { defaults?.set(newValue, forKey: "supabaseAnonKey") }
    }

    static var familyToken: String {
        get { defaults?.string(forKey: "familyToken") ?? "" }
        set { defaults?.set(newValue, forKey: "familyToken") }
    }

    static var cachedSnapshot: CachedSnapshot? {
        get {
            if let stored = defaults?.dictionary(forKey: "cachedSnapshot"), let data = stored["data"] as? Data {
                return CachedSnapshot(data: data, receivedAt: stored["receivedAt"] as? Date)
            }
            return defaults?.data(forKey: "cachedSnapshot").map { CachedSnapshot(data: $0, receivedAt: nil) }
        }
        set {
            var stored: [String: Any] = [:]
            stored["data"] = newValue?.data
            stored["receivedAt"] = newValue?.receivedAt
            defaults?.set(stored.isEmpty ? nil : stored, forKey: "cachedSnapshot")
        }
    }

    static var appLanguage: String {
        get { defaults?.string(forKey: "appLanguage") ?? "" }
        set { defaults?.set(newValue, forKey: "appLanguage") }
    }

    static var appTheme: String {
        get { defaults?.string(forKey: "appTheme") ?? "" }
        set { defaults?.set(newValue, forKey: "appTheme") }
    }
}
