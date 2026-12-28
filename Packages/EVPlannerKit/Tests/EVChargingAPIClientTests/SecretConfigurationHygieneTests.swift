import Foundation
import Testing

/// Repository-hygiene checks for the secret configuration files ADR-0021
/// governs. These are filesystem/git checks, not `EVChargingAPIClient`
/// behavior tests — they live here because this target is where the
/// secret-handling contract (`GoingElectricClient`'s `SecretProviding`
/// dependency) is otherwise tested.
@Suite("Secret configuration hygiene")
struct SecretConfigurationHygieneTests {
    private var repositoryRoot: URL {
        // Tests/EVChargingAPIClientTests -> Tests -> EVPlannerKit -> Packages -> repo root
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }

    @Test func secretsXcconfigIsNotTrackedByGit() throws {
        let path = repositoryRoot.appendingPathComponent("Config/Secrets.xcconfig").path
        guard FileManager.default.fileExists(atPath: path) else {
            // Nothing to check on a machine that hasn't configured a local
            // secret yet — the template-placeholder test below still covers
            // the "never ship the placeholder as real" contract.
            return
        }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/git")
        process.arguments = ["ls-files", "--error-unmatch", "Config/Secrets.xcconfig"]
        process.currentDirectoryURL = repositoryRoot
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()

        // `git ls-files --error-unmatch` exits non-zero when the path is NOT
        // tracked — that is the required, passing state.
        #expect(process.terminationStatus != 0, "Config/Secrets.xcconfig must never be tracked by git")
    }

    @Test func templatePlaceholderIsNeverARealLookingKey() throws {
        let path = repositoryRoot.appendingPathComponent("Config/Secrets.template.xcconfig").path
        let contents = try String(contentsOfFile: path, encoding: .utf8)
        #expect(contents.contains("REPLACE_WITH_REAL_KEY"))
    }
}
