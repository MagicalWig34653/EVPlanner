import EVApplication
import Foundation

/// Errors surfaced while reading configuration this app needs to run.
/// Deliberately distinct from `EVApplication.ChargingStationError
/// .missingAPIKey`, which is a per-request adapter failure — this one means
/// the app's own build/deployment configuration is incomplete. In practice
/// that's discovered lazily, the first time `GoingElectricClient` performs a
/// request and reads the secret through this provider, not at composition-root
/// construction time — `ChargingStationsComposer` builds the client eagerly,
/// but nothing calls `goingElectricAPIKey()` until then.
public enum AppConfigurationError: Error, Sendable, Equatable {
    case missingGoingElectricAPIKey
}

/// Reads `GoingElectricAPIKey` from the app's `Info.plist` — the only place
/// in this codebase that reads `Bundle`/`Info.plist` for this value.
/// `GoingElectricClient` never reads `Bundle` itself; it only ever sees a
/// `SecretProviding` conformance.
///
/// **Resolved (Slice 6, ADR-0024):** the app target's `EVPlanner.xcodeproj`
/// previously used `GENERATE_INFOPLIST_FILE = YES`, whose synthesis only
/// materializes Apple's own recognized Info.plist keys (`CFBundle*`, `UI*`,
/// `LS*`, ...) from `INFOPLIST_KEY_*` build settings — a custom key like
/// `GoingElectricAPIKey` was silently dropped even though the build setting
/// itself resolved correctly. The app target now ships a checked-in
/// `EVPlanner/Info.plist` (reproducing every key the generator previously
/// synthesized, plus `GoingElectricAPIKey = $(GOINGELECTRIC_API_KEY)`) with
/// `GENERATE_INFOPLIST_FILE = NO`, so build-setting substitution into the
/// checked-in file resolves the key correctly. See ADR-0024 for the full
/// mechanism and ADR-0021 for the `Config/Secrets.xcconfig` it substitutes
/// from.
///
/// A key shipped inside an app bundle is extractable by anyone willing to
/// do static analysis of the compiled binary (docs/adr/0019, docs/adr/0021)
/// — this type is a configuration mechanism, not an access-control one, and
/// must never be described as the latter in any documentation or UI copy.
public struct InfoPlistSecretProvider: SecretProviding {
    private let bundle: Bundle

    public init(bundle: Bundle = .main) {
        self.bundle = bundle
    }

    public func goingElectricAPIKey() throws -> String {
        guard
            let value = bundle.object(forInfoDictionaryKey: "GoingElectricAPIKey") as? String,
            !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
            value != "REPLACE_WITH_REAL_KEY"
        else {
            throw AppConfigurationError.missingGoingElectricAPIKey
        }
        return value
    }
}
