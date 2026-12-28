import EVCore
import EVDomain

/// CRUD for the single `UserPreferences` aggregate (`SyncedStore`,
/// `04-PERSISTENCE-AND-SYNC.md`). Implemented by `EVPersistence`.
///
/// No `fetch` can return `nil`/throw "not found" the way other repositories'
/// `fetch(id:)` do: before the user has ever changed a setting there is
/// simply no saved row, and `UserPreferences()`'s defaults are that state's
/// true value, not a fabricated placeholder.
public protocol UserPreferencesRepository: Sendable {
    func fetchPreferences() async throws -> UserPreferences
    func save(_ preferences: UserPreferences) async throws
}
