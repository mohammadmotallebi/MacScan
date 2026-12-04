import CryptoKit
import Foundation
import Security

// Keeps Sorvik up to date from its GitHub releases. It only asks GitHub for the latest release
// (nothing about this Mac is sent), then downloads the disk image, checks it against the checksum
// GitHub keeps for the file, and installs it over the running copy.

/// A version like "1.1" or "v1.10.2". Compares number by number, so 1.10 is newer than 1.9.
public struct AppVersion: Comparable, Sendable, CustomStringConvertible {
    public var parts: [Int]

    public init?(_ text: String) {
        var t = text.trimmingCharacters(in: .whitespaces)
        if t.lowercased().hasPrefix("v") { t.removeFirst() }
        let parts = t.split(separator: ".").map { Int($0) }
        guard !parts.isEmpty, !parts.contains(nil) else { return nil }
        self.parts = parts.compactMap { $0 }
    }

    public static func < (a: AppVersion, b: AppVersion) -> Bool {
        for i in 0..<max(a.parts.count, b.parts.count) {
            let x = i < a.parts.count ? a.parts[i] : 0
            let y = i < b.parts.count ? b.parts[i] : 0
            if x != y { return x < y }
        }
        return false
    }

    public static func == (a: AppVersion, b: AppVersion) -> Bool { !(a < b) && !(b < a) }

    public var description: String { parts.map(String.init).joined(separator: ".") }
}

/// The latest release on GitHub.
public struct ReleaseInfo: Sendable, Equatable {
    public var version: AppVersion
    public var title: String
    public var notes: String
    public var page: URL
    public var download: URL
    public var size: Int64
    /// From GitHub's own checksum for the file. Nil means it can't be checked, so it won't be installed.
    public var sha256: String?

    /// Just the "What's new" part of the release notes, without the manual install steps.
    public var whatsNew: String {
        let lines = notes.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n")
        guard let start = lines.firstIndex(where: { $0.lowercased().hasPrefix("## what") }) else {
            return notes.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        let rest = lines[(start + 1)...]
        let end = rest.firstIndex(where: { $0.hasPrefix("## ") }) ?? rest.endIndex
        return rest[..<end].joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Reads GitHub's "latest release" answer. Throws when there's no version or no disk image.
    public static func parse(_ data: Data) throws -> ReleaseInfo {
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let tag = json["tag_name"] as? String, let version = AppVersion(tag),
              let pageText = json["html_url"] as? String, let page = URL(string: pageText)
        else { throw UpdateError.badAnswer }
        let assets = json["assets"] as? [[String: Any]] ?? []
        guard let dmg = assets.first(where: { ($0["name"] as? String)?.lowercased().hasSuffix(".dmg") == true }),
              let urlText = dmg["browser_download_url"] as? String, let url = URL(string: urlText)
        else { throw UpdateError.noDownload }
        let digest = (dmg["digest"] as? String).flatMap { d in
            d.lowercased().hasPrefix("sha256:") ? String(d.dropFirst(7)).lowercased() : nil
        }
        return ReleaseInfo(version: version, title: json["name"] as? String ?? tag,
                           notes: json["body"] as? String ?? "", page: page, download: url,
                           size: (dmg["size"] as? NSNumber)?.int64Value ?? 0, sha256: digest)
    }
}

public enum UpdateError: Error, LocalizedError, Equatable {
    case offline(String)
    case badAnswer
    case noDownload
    case noChecksum
    case checksumMismatch
    case wrongApp
    case notNewer
    case badSignature
    case couldNotSign(String)

    public var errorDescription: String? {
        switch self {
        case .offline(let why): "Sorvik couldn't reach GitHub: \(why)"
        case .badAnswer: "GitHub's answer didn't make sense. Try again later."
        case .noDownload: "The new release has no disk image to download."
        case .noChecksum: "GitHub has no checksum for this download, so Sorvik won't install it. You can download it from the release page instead."
        case .checksumMismatch: "The download doesn't match GitHub's checksum. It may be damaged, so it wasn't installed."
        case .wrongApp: "The download doesn't contain Sorvik, so nothing was installed."
        case .notNewer: "The download isn't newer than this copy, so nothing was installed."
        case .badSignature: "The app in the download is damaged (its signature is broken), so nothing was installed."
        case .couldNotSign(let why): "Sorvik couldn't sign the new copy with your developer certificate, so nothing was installed. \(why)"
        }
    }
}

/// Asks GitHub for the latest release.
public struct UpdateChecker: Sendable {
    public typealias Fetch = @Sendable (URL) async throws -> Data

    public static let repo = "mohammadmotallebi/Sorvik"
    var fetch: Fetch

    public init(fetch: @escaping Fetch = UpdateChecker.systemFetch) { self.fetch = fetch }

    public static let systemFetch: Fetch = { url in
        var request = URLRequest(url: url, timeoutInterval: 20)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("Sorvik", forHTTPHeaderField: "User-Agent")
        let data: Data, response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: request)
        } catch {
            throw UpdateError.offline(error.localizedDescription)
        }
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            throw UpdateError.offline("GitHub answered with code \((response as? HTTPURLResponse)?.statusCode ?? 0).")
        }
        return data
    }

    public func latest() async throws -> ReleaseInfo {
        try ReleaseInfo.parse(try await fetch(URL(string: "https://api.github.com/repos/\(Self.repo)/releases/latest")!))
    }

    /// The latest release when it's newer than `current`, else nil.
    public func newer(than current: AppVersion) async throws -> ReleaseInfo? {
        let release = try await latest()
        return release.version > current ? release : nil
    }

    /// Automatic checks happen at most once a day.
    public static func isDue(lastCheck: Date?, now: Date = Date()) -> Bool {
        guard let lastCheck else { return true }
        return now.timeIntervalSince(lastCheck) >= 24 * 3600 || now < lastCheck
    }
}

/// Downloads a release, checks it and installs it over the current copy.
public struct UpdateInstaller: Sendable {
    /// Downloads to a file of its own and reports how far it got (0...1).
    public typealias Download = @Sendable (URL, @escaping @Sendable (Double) -> Void) async throws -> URL
    public typealias VerifySignature = @Sendable (URL) async -> Bool
    /// Signs the new copy in place, for copies that carry a developer certificate.
    public typealias Resign = @Sendable (URL) async throws -> Void
    public enum Step: Sendable { case downloading, checking, installing }

    var currentApp: URL
    var bundleID: String
    var currentVersion: AppVersion
    var download: Download
    var verifySignature: VerifySignature
    var opener: InstallerOpener
    var installer: AppInstaller
    var resign: Resign?

    public init(currentApp: URL, bundleID: String, currentVersion: AppVersion,
                download: @escaping Download = UpdateInstaller.systemDownload,
                verifySignature: @escaping VerifySignature = UpdateInstaller.systemVerify,
                resign: Resign? = nil,
                opener: InstallerOpener = InstallerOpener(),
                installer: AppInstaller? = nil) {
        self.resign = resign
        self.currentApp = currentApp
        self.bundleID = bundleID
        self.currentVersion = currentVersion
        self.download = download
        self.verifySignature = verifySignature
        self.opener = opener
        self.installer = installer ?? AppInstaller(destination: currentApp.deletingLastPathComponent())
    }

    public static let systemDownload: Download = { url, progress in
        let kept = FileManager.default.temporaryDirectory.appendingPathComponent("Sorvik-update-\(UUID().uuidString).dmg")
        do {
            let (bytes, response) = try await URLSession.shared.bytes(from: url)
            guard (response as? HTTPURLResponse)?.statusCode == 200 else {
                throw UpdateError.offline("The download failed (code \((response as? HTTPURLResponse)?.statusCode ?? 0)).")
            }
            let expected = response.expectedContentLength
            FileManager.default.createFile(atPath: kept.path, contents: nil)
            let handle = try FileHandle(forWritingTo: kept)
            defer { try? handle.close() }
            let chunk = 1 << 16
            var buffer = Data(capacity: chunk)
            var written: Int64 = 0
            for try await byte in bytes {
                buffer.append(byte)
                guard buffer.count == chunk else { continue }
                try handle.write(contentsOf: buffer)
                written += Int64(chunk)
                buffer.removeAll(keepingCapacity: true)
                if expected > 0 { progress(min(1, Double(written) / Double(expected))) }
            }
            try handle.write(contentsOf: buffer)
            progress(1)
            return kept
        } catch let error as UpdateError {
            try? FileManager.default.removeItem(at: kept)
            throw error
        } catch {
            try? FileManager.default.removeItem(at: kept)
            throw UpdateError.offline(error.localizedDescription)
        }
    }

    public static let systemVerify: VerifySignature = { app in
        await SecurityPosture.systemRunner("/usr/bin/codesign", ["--verify", "--deep", "--strict", app.path])?.exitCode == 0
    }

    /// Returns where the new copy went. Throws without touching the current copy when any check fails.
    /// `progress` covers the whole update (0...1); downloading is most of it.
    public func install(_ release: ReleaseInfo, step: @Sendable (Step) -> Void = { _ in },
                        progress: @escaping @Sendable (Double) -> Void = { _ in }) async throws -> URL {
        guard let expected = release.sha256 else { throw UpdateError.noChecksum }
        step(.downloading)
        progress(0)
        let file = try await download(release.download) { progress($0 * 0.8) }
        defer { try? FileManager.default.removeItem(at: file) }

        step(.checking)
        progress(0.82)
        guard try Self.sha256(of: file) == expected else { throw UpdateError.checksumMismatch }
        let opened = try await opener.open(file)
        do {
            let target = try await checkAndInstall(opened, step: step, progress: progress)
            await opener.close(opened)
            progress(1)
            return target
        } catch {
            await opener.close(opened)
            throw error
        }
    }

    private func checkAndInstall(_ opened: OpenedInstaller, step: @Sendable (Step) -> Void,
                                 progress: @Sendable (Double) -> Void) async throws -> URL {
        guard let app = opened.apps.first(where: { AppInspector.info(of: $0)?["CFBundleIdentifier"] as? String == bundleID }) else {
            throw UpdateError.wrongApp
        }
        guard let text = AppInspector.info(of: app)?["CFBundleShortVersionString"] as? String,
              let version = AppVersion(text), version > currentVersion else { throw UpdateError.notNewer }
        guard await verifySignature(app) else { throw UpdateError.badSignature }
        progress(0.86)

        var source = app
        var signedCopy: URL?
        defer { if let signedCopy { try? FileManager.default.removeItem(at: signedCopy) } }
        if let resign {
            // the download may be a read-only disk image, so sign a copy
            let folder = FileManager.default.temporaryDirectory.appendingPathComponent("Sorvik-update-\(UUID().uuidString)")
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            signedCopy = folder
            source = folder.appendingPathComponent(app.lastPathComponent)
            try FileManager.default.copyItem(at: app, to: source)
            try await resign(source)
            guard await verifySignature(source) else { throw UpdateError.couldNotSign("The signed copy didn't check out.") }
        }
        step(.installing)
        progress(0.92)
        return try await installer.install(source)
    }

    static func sha256(of file: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: file)
        defer { try? handle.close() }
        var hash = SHA256()
        while let chunk = try handle.read(upToCount: 1 << 20), !chunk.isEmpty { hash.update(data: chunk) }
        return hash.finalize().map { String(format: "%02x", $0) }.joined()
    }
}

/// How this running copy is signed.
public enum SelfSignature {
    /// For a copy signed with a developer certificate: signs updates with that same certificate, so macOS
    /// sees the same app and keeps its Full Disk Access. Nil for public builds, or when the certificate
    /// isn't in this Mac's keychain.
    public static func resigner() async -> UpdateInstaller.Resign? {
        guard teamID() != nil, let hash = leafCertificateSHA1(),
              let identities = await SecurityPosture.systemRunner("/usr/bin/security", ["find-identity", "-v", "-p", "codesigning"]),
              identities.text.uppercased().contains(hash) else { return nil }
        return { app in
            let result = await SecurityPosture.systemRunner("/usr/bin/codesign", [
                "--force", "--deep", "--sign", hash, "--options", "runtime", "--preserve-metadata=entitlements", "--timestamp=none", app.path,
            ])
            guard result?.exitCode == 0 else {
                throw UpdateError.couldNotSign(result?.text.trimmingCharacters(in: .whitespacesAndNewlines) ?? "")
            }
        }
    }

    /// SHA-1 of this copy's signing certificate, the way `codesign --sign` and `security` name it.
    static func leafCertificateSHA1() -> String? {
        guard let info = signingInfo(),
              let leaf = (info[kSecCodeInfoCertificates as String] as? [SecCertificate])?.first else { return nil }
        let data = SecCertificateCopyData(leaf) as Data
        return Insecure.SHA1.hash(data: data).map { String(format: "%02X", $0) }.joined()
    }

    static func signingInfo() -> [String: Any]? {
        var code: SecCode?
        guard SecCodeCopySelf([], &code) == errSecSuccess, let code else { return nil }
        var staticCode: SecStaticCode?
        guard SecCodeCopyStaticCode(code, [], &staticCode) == errSecSuccess, let staticCode else { return nil }
        var info: CFDictionary?
        guard SecCodeCopySigningInformation(staticCode, SecCSFlags(rawValue: kSecCSSigningInformation), &info) == errSecSuccess else { return nil }
        return info as? [String: Any]
    }

    /// The Team ID of the running app, or nil for ad-hoc and unsigned builds (like the public releases).
    public static func teamID() -> String? {
        signingInfo()?[kSecCodeInfoTeamIdentifier as String] as? String
    }
}
