import EVApplication
import EVMapKitAdapters

/// The single, central, injectable configuration point every adapter that
/// needs a secret, "now", or the device's location is constructed from, so
/// no adapter reads `Bundle`/`ProcessInfo`/`Date()`/`CLLocationManager`
/// directly and every dependency is substitutable in tests.
/// `EVAppComposition` is the only module that constructs the production
/// `InfoPlistSecretProvider`/`SystemClock`/`CoreLocationAdapter`.
/// `ChargingStationsComposer` (Slice 6) is the first real consumer,
/// constructing `GoingElectricClient` behind `FindNearbyChargingStationsUseCase`.
public struct AppConfiguration: Sendable {
    public let secrets: SecretProviding
    public let clock: ClockProviding
    public let location: LocationPort

    public init(
        secrets: SecretProviding = InfoPlistSecretProvider(),
        clock: ClockProviding = SystemClock(),
        location: LocationPort = CoreLocationAdapter()
    ) {
        self.secrets = secrets
        self.clock = clock
        self.location = location
    }
}
