import Foundation
import Testing
@testable import SorvikCore

/// Moving data from the app's old name (MacScan). Everything runs in temp folders and test-only settings.
@Suite struct LegacyMigrationTests {
    let logger = FileLogger(directory: FileManager.default.temporaryDirectory.appendingPathComponent("SorvikTestLogs"))
    /// Keychain items that never exist, so the real keychain is never touched.
    let noKey = KeychainStore(service: "SorvikTests.none.\(UUID().uuidString)", account: "none")

    @Test func movesDataAndSettingsOnce() throws {
        let home = try TempDir()
        let old = home.url.appendingPathComponent("Library/Application Support/MacScan")
        try home.write("Library/Application Support/MacScan/History/scan1.json", "old scan")
        try home.write("Library/Application Support/MacScan/ignored.json", "[1]")
        try home.write("Library/Application Support/MacScan/Quarantine/abc/payload", "bad")
        chmod(home.url.appendingPathComponent("Library/Application Support/MacScan/Quarantine/abc/payload").path, 0)
        try home.write("Library/Logs/MacScan/MacScan.log", "log")
        // The new app already started and made some of its folders.
        try home.write("Library/Application Support/Sorvik/History/scan2.json", "new scan")
        try FileManager.default.createDirectory(at: home.url.appendingPathComponent("Library/Application Support/Sorvik/Quarantine"), withIntermediateDirectories: true)
        try home.write("Library/Application Support/Sorvik/ignored.json", "[2]")

        let suite = "SorvikTests.\(UUID().uuidString)"
        let oldDomain = suite + ".old"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer {
            defaults.removePersistentDomain(forName: suite)
            defaults.removePersistentDomain(forName: oldDomain)
        }
        defaults.setPersistentDomain(["settings": "old", "kept": 1], forName: oldDomain)
        defaults.set("new", forKey: "settings")

        let result = LegacyMigration.run(home: home.url, defaults: defaults, oldDomain: oldDomain, newBundleID: suite,
                                         oldKey: noKey, newKey: noKey, appFolders: [], logger: logger)
        #expect(result.movedData && result.movedSettings && !result.movedKey && result.trashedOldApp == nil)

        let new = home.url.appendingPathComponent("Library/Application Support/Sorvik")
        let read = { (path: String) in try? String(contentsOf: new.appendingPathComponent(path), encoding: .utf8) }
        #expect(read("History/scan1.json") == "old scan")
        #expect(read("History/scan2.json") == "new scan")
        #expect(read("ignored.json") == "[2]", "what the new app already has is never overwritten")
        var info = stat()
        #expect(lstat(new.appendingPathComponent("Quarantine/abc/payload").path, &info) == 0, "locked quarantine items move too")
        #expect(FileManager.default.fileExists(atPath: home.url.appendingPathComponent("Library/Logs/Sorvik/MacScan.log").path))
        #expect(defaults.string(forKey: "settings") == "new")
        #expect(defaults.integer(forKey: "kept") == 1)
        #expect(defaults.persistentDomain(forName: oldDomain)?.isEmpty ?? true)
        // Only the old ignore list is left behind (the new one won); everything else moved.
        #expect((try? FileManager.default.contentsOfDirectory(atPath: old.path)) == ["ignored.json"])

        try home.write("Library/Application Support/MacScan/late.json", "x")
        let again = LegacyMigration.run(home: home.url, defaults: defaults, oldDomain: oldDomain, newBundleID: suite,
                                        oldKey: noKey, newKey: noKey, appFolders: [], logger: logger)
        #expect(!again.didAnything, "runs once")
        chmod(new.appendingPathComponent("Quarantine/abc/payload").path, 0o600)
    }

    @Test func nothingToMove() throws {
        let home = try TempDir()
        let suite = "SorvikTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let result = LegacyMigration.run(home: home.url, defaults: defaults, oldDomain: suite + ".old", newBundleID: suite,
                                         oldKey: noKey, newKey: noKey, appFolders: [], logger: logger)
        #expect(!result.didAnything)
        #expect(!FileManager.default.fileExists(atPath: home.url.appendingPathComponent("Library/Application Support/Sorvik").path))
    }

    @Test func oldAgentsAreRemovedAndCountAsOwn() async throws {
        let dir = try TempDir()
        try dir.write("com.local.MacScan.startup-watcher.plist", "<plist/>")
        try dir.write("com.other.thing.plist", "<plist/>")
        let launchctl = FakeLaunchctl()
        let agent = BackgroundAgent(executable: URL(fileURLWithPath: "/Applications/Sorvik.app/Contents/MacOS/Sorvik"),
                                    directory: dir.url, launchctl: launchctl, domain: "gui/501", retryDelay: .zero)
        try await agent.sync(settings: ScanSettings(), logger: logger)

        let names = try FileManager.default.contentsOfDirectory(atPath: dir.url.path)
        #expect(!names.contains { $0.hasPrefix("com.local.MacScan.") }, "the old agent is gone")
        #expect(names.contains("com.other.thing.plist"), "other agents are never touched")
        #expect(launchctl.calls.contains(["bootout", "gui/501/com.local.MacScan.startup-watcher"]))
        #expect(BackgroundAgent.isOwn("com.local.MacScan.downloads-watcher.plist"))
        #expect(BackgroundAgent.isOwn("com.local.Sorvik.downloads-watcher"))
        #expect(!BackgroundAgent.isOwn("com.local.Other.plist"))
    }
}
