import CryptoKit
import Foundation
import Testing
@testable import MacScanCore

@Suite struct UpdateTests {
    static func releaseJSON(tag: String = "v1.2", digest: String? = "sha256:ABC123", dmg: Bool = true) -> Data {
        var asset: [String: Any] = ["name": dmg ? "MacScan-1.2.dmg" : "notes.txt", "size": 8_280_577,
                                    "browser_download_url": "https://github.com/x/MacScan/releases/download/\(tag)/MacScan-1.2.dmg"]
        if let digest { asset["digest"] = digest }
        let json: [String: Any] = [
            "tag_name": tag, "name": "MacScan 1.2", "html_url": "https://github.com/x/MacScan/releases/tag/\(tag)",
            "body": "**Requires macOS 26**\r\n\r\n## What's new\r\n\r\n- **Updates:** MacScan updates itself.\r\n\r\n## Update or install\r\n\r\n1. Drag it.\r\n\r\nSHA-256: abc",
            "assets": [asset],
        ]
        return try! JSONSerialization.data(withJSONObject: json)
    }

    @Test func comparesVersions() {
        #expect(AppVersion("1.10")! > AppVersion("1.9")!)
        #expect(AppVersion("v1.2")! > AppVersion("1.1.9")!)
        #expect(AppVersion("1.1")! == AppVersion("1.1.0")!)
        #expect(!(AppVersion("1.1")! > AppVersion("1.1")!))
        #expect(AppVersion("1.1-beta") == nil && AppVersion("") == nil)
        #expect(AppVersion("v2.0.1")!.description == "2.0.1")
    }

    @Test func readsGitHubsAnswer() throws {
        let r = try ReleaseInfo.parse(Self.releaseJSON())
        #expect(r.version.description == "1.2" && r.title == "MacScan 1.2")
        #expect(r.download.lastPathComponent == "MacScan-1.2.dmg" && r.size == 8_280_577)
        #expect(r.sha256 == "abc123", "lowercased, without the sha256: prefix")
        #expect(r.whatsNew == "- **Updates:** MacScan updates itself.", "only the what's new part")
        #expect(try ReleaseInfo.parse(Self.releaseJSON(digest: nil)).sha256 == nil)
        #expect(throws: UpdateError.noDownload) { try ReleaseInfo.parse(Self.releaseJSON(dmg: false)) }
        #expect(throws: UpdateError.badAnswer) { try ReleaseInfo.parse(Self.releaseJSON(tag: "latest")) }
    }

    @Test func findsOnlyNewerReleases() async throws {
        let checker = UpdateChecker { url in
            #expect(url.absoluteString == "https://api.github.com/repos/mohammadmotallebi/MacScan/releases/latest")
            return Self.releaseJSON()
        }
        #expect(try await checker.newer(than: AppVersion("1.1")!)?.version.description == "1.2")
        #expect(try await checker.newer(than: AppVersion("1.2")!) == nil)
    }

    @Test func checksAtMostOnceADay() {
        let now = Date()
        #expect(UpdateChecker.isDue(lastCheck: nil, now: now))
        #expect(!UpdateChecker.isDue(lastCheck: now.addingTimeInterval(-3600), now: now))
        #expect(UpdateChecker.isDue(lastCheck: now.addingTimeInterval(-25 * 3600), now: now))
        #expect(UpdateChecker.isDue(lastCheck: now.addingTimeInterval(3600), now: now), "clock moved back")
    }

    /// A disk image holding an app with this bundle ID and version, and its release info.
    /// Zips are much cheaper than disk images, so only one test uses a real disk image.
    func makeRelease(in dir: TempDir, bundleID: String, version: String, digest: String? = nil, diskImage: Bool = false) throws -> (URL, ReleaseInfo) {
        let src = try TempDir()
        let app = try src.makeApp("MacScan")
        let plistURL = app.appendingPathComponent("Contents/Info.plist")
        var plist = try PropertyListSerialization.propertyList(from: Data(contentsOf: plistURL), format: nil) as! [String: Any]
        plist["CFBundleIdentifier"] = bundleID
        plist["CFBundleShortVersionString"] = version
        try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0).write(to: plistURL)
        let dmg = dir.url.appendingPathComponent("MacScan-\(version).\(diskImage ? "dmg" : "zip")")
        if diskImage {
            try shell("/usr/bin/hdiutil", ["create", "-quiet", "-srcfolder", src.url.path, "-volname", "MacScan", "-format", "UDZO", dmg.path])
        } else {
            try shell("/usr/bin/ditto", ["-c", "-k", "--keepParent", app.path, dmg.path])
        }
        let sha = try UpdateInstaller.sha256(of: dmg)
        var release = try ReleaseInfo.parse(Self.releaseJSON(tag: "v\(version)", digest: "sha256:\(digest ?? sha)"))
        release.download = dmg
        return (dmg, release)
    }

    func installer(apps: TempDir, trash: TempDir, work: TempDir, signatureOK: Bool = true) -> UpdateInstaller {
        let workURL = work.url
        return UpdateInstaller(
            currentApp: apps.url.appendingPathComponent("MacScan.app"), bundleID: "com.example.macscan", currentVersion: AppVersion("1.1")!,
            download: { url in
                // Stands in for the network: a copy that the updater may delete.
                let copy = workURL.appendingPathComponent(UUID().uuidString + "." + url.pathExtension)
                try FileManager.default.copyItem(at: url, to: copy)
                return copy
            },
            verifySignature: { _ in signatureOK },
            opener: InstallerOpener(tempRoot: work.url.appendingPathComponent("open")),
            installer: AppInstaller(destination: apps.url, trasher: FolderTrasher(folder: trash.url), admin: RecordingAdminRunner(), userTrash: trash.url))
    }

    func version(of app: URL) -> String? {
        AppInspector.info(of: app)?["CFBundleShortVersionString"] as? String
    }

    @Test func installsAVerifiedUpdate() async throws {
        let apps = try TempDir(), trash = try TempDir(), work = try TempDir(), dl = try TempDir()
        let old = try apps.makeApp("MacScan")
        let (_, release) = try makeRelease(in: dl, bundleID: "com.example.macscan", version: "1.2", diskImage: true)
        let target = try await installer(apps: apps, trash: trash, work: work).install(release)
        #expect(target.path == old.path && version(of: target) == "1.2")
        #expect(try FileManager.default.contentsOfDirectory(atPath: trash.url.path).count == 1, "old copy in the Trash")
        #expect(try FileManager.default.contentsOfDirectory(atPath: work.url.path).filter { $0.hasSuffix(".dmg") }.isEmpty, "download deleted")
        #expect(try FileManager.default.contentsOfDirectory(atPath: work.url.appendingPathComponent("open").path).isEmpty, "image ejected")
    }

    @Test func refusesBadDownloads() async throws {
        let apps = try TempDir(), trash = try TempDir(), work = try TempDir(), dl = try TempDir()
        let old = try apps.makeApp("MacScan")
        func expectUntouched() { #expect(version(of: old) == nil && FileManager.default.fileExists(atPath: old.path)) }

        let (_, wrongSum) = try makeRelease(in: dl, bundleID: "com.example.macscan", version: "1.2", digest: String(repeating: "0", count: 64))
        await #expect(throws: UpdateError.checksumMismatch) { try await installer(apps: apps, trash: trash, work: work).install(wrongSum) }

        var noSum = wrongSum
        noSum.sha256 = nil
        await #expect(throws: UpdateError.noChecksum) { try await installer(apps: apps, trash: trash, work: work).install(noSum) }

        let (_, otherApp) = try makeRelease(in: dl, bundleID: "com.example.other", version: "1.3")
        await #expect(throws: UpdateError.wrongApp) { try await installer(apps: apps, trash: trash, work: work).install(otherApp) }

        let (_, older) = try makeRelease(in: dl, bundleID: "com.example.macscan", version: "1.0")
        await #expect(throws: UpdateError.notNewer) { try await installer(apps: apps, trash: trash, work: work).install(older) }

        let (_, broken) = try makeRelease(in: dl, bundleID: "com.example.macscan", version: "1.4")
        await #expect(throws: UpdateError.badSignature) { try await installer(apps: apps, trash: trash, work: work, signatureOK: false).install(broken) }

        expectUntouched()
        #expect(try FileManager.default.contentsOfDirectory(atPath: trash.url.path).isEmpty)
        #expect(try FileManager.default.contentsOfDirectory(atPath: work.url.path).filter { $0.hasSuffix(".zip") }.isEmpty, "downloads deleted")
        #expect(try FileManager.default.contentsOfDirectory(atPath: work.url.appendingPathComponent("open").path).isEmpty, "unpacked copies deleted")
    }

    @Test func hashesFiles() throws {
        let dir = try TempDir()
        let file = dir.url.appendingPathComponent("a.txt")
        try Data("hello".utf8).write(to: file)
        #expect(try UpdateInstaller.sha256(of: file) == "2cf24dba5fb0a30e26e83b2ac5b9e29e1b161e5c1fa7425e73043362938b9824")
    }
}

/// Reads the real latest release from GitHub (read-only). Run with MACSCAN_UPDATE_PROBE=1.
@Test(.enabled(if: ProcessInfo.processInfo.environment["MACSCAN_UPDATE_PROBE"] == "1"))
func realUpdateProbe() async throws {
    let r = try await UpdateChecker().latest()
    print("Latest: \(r.version) \(r.title) \(r.download.lastPathComponent) \(r.size) bytes sha256=\(r.sha256 ?? "none")")
    print("What's new:\n\(r.whatsNew)")
}

/// Downloads the real latest release and installs it into a temp folder, as if updating from 1.0.
/// Never touches /Applications. Run with MACSCAN_UPDATE_PROBE=1.
@Test(.enabled(if: ProcessInfo.processInfo.environment["MACSCAN_UPDATE_PROBE"] == "1"))
func realUpdateInstallProbe() async throws {
    let apps = try TempDir(), trash = try TempDir()
    let release = try await UpdateChecker().latest()
    let installer = UpdateInstaller(
        currentApp: apps.url.appendingPathComponent("MacScan.app"), bundleID: "com.local.MacScan", currentVersion: AppVersion("1.0")!,
        installer: AppInstaller(destination: apps.url, trasher: FolderTrasher(folder: trash.url), admin: RecordingAdminRunner(), userTrash: trash.url))
    let start = Date()
    let target = try await installer.install(release) { print("Step: \($0)") }
    let version = AppInspector.info(of: target)?["CFBundleShortVersionString"] as? String
    print("Installed \(version ?? "?") at \(target.path) in \(String(format: "%.1f", Date().timeIntervalSince(start))) s")
    #expect(version == release.version.description)
    let verify = try shell("/usr/bin/codesign", ["--verify", "--deep", "--strict", target.path])
    print("codesign verify ok: \(verify)")
}
