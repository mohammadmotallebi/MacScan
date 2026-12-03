import Foundation
import Security

/// The app used to be called MacScan (bundle ID com.local.MacScan). On first launch as Sorvik this
/// moves the user's data over: settings, history, quarantine, ClamAV database, logs and the VirusTotal key.
/// The old launch agents are removed by `BackgroundAgent.sync`, which then installs the new ones.
public enum LegacyMigration {
    public static let oldBundleID = "com.local.MacScan"
    public static let oldName = "MacScan"
    public static let oldKeychainService = "MacScan.VirusTotal"
    static let doneKey = "migratedFromMacScan"

    public struct Result: Sendable, Equatable {
        public var movedData = false
        public var movedSettings = false
        public var movedKey = false
        /// The old app, moved to the Trash.
        public var trashedOldApp: URL?

        public var didAnything: Bool { movedData || movedSettings || movedKey || trashedOldApp != nil }
    }

    /// Safe to call on every launch: it does its work once.
    @discardableResult
    public static func run(home: URL = AppPaths.home, defaults: UserDefaults = .standard,
                           oldDomain: String = oldBundleID, newBundleID: String? = Bundle.main.bundleIdentifier,
                           oldKey: KeychainStore = KeychainStore(service: oldKeychainService, account: "api-key"),
                           newKey: KeychainStore = .virusTotal,
                           appFolders: [URL] = [URL(fileURLWithPath: "/Applications")],
                           logger: FileLogger = .shared) -> Result {
        var result = Result()
        guard !defaults.bool(forKey: doneKey) else { return result }

        let library = home.appendingPathComponent("Library", isDirectory: true)
        result.movedData = merge(library.appendingPathComponent("Application Support/\(oldName)"),
                                 into: library.appendingPathComponent("Application Support/Sorvik"))
        _ = merge(library.appendingPathComponent("Logs/\(oldName)"), into: library.appendingPathComponent("Logs/Sorvik"))

        if let old = defaults.persistentDomain(forName: oldDomain), !old.isEmpty {
            let current = newBundleID.flatMap { defaults.persistentDomain(forName: $0) } ?? [:]
            for (key, value) in old where current[key] == nil { defaults.set(value, forKey: key) }
            defaults.removePersistentDomain(forName: oldDomain)
            result.movedSettings = true
        }

        // Look first without reading the secret: reading it may ask the user to allow access.
        if oldKey.exists(), newKey.read() == nil, let value = oldKey.read(), newKey.save(value) {
            oldKey.delete()
            result.movedKey = true
        }

        for folder in appFolders {
            let old = folder.appendingPathComponent("\(oldName).app")
            guard Bundle(url: old)?.bundleIdentifier == oldBundleID else { continue }
            var trashed: NSURL?
            if (try? FileManager.default.trashItem(at: old, resultingItemURL: &trashed)) != nil {
                result.trashedOldApp = old
            }
        }

        defaults.set(true, forKey: doneKey)
        if result.didAnything { logger.info("Moved data from \(oldName): \(result)") }
        return result
    }

    /// Moves `old` to `new`. When `new` already exists (something made it first), moves each item that's
    /// missing there, going into folders both have; an empty file or folder there never blocks the old one.
    /// Nothing that's already in `new` is overwritten. Returns true when anything moved.
    static func merge(_ old: URL, into new: URL) -> Bool {
        let fm = FileManager.default
        var isDir: ObjCBool = false
        guard fm.fileExists(atPath: old.path, isDirectory: &isDir), isDir.boolValue else { return false }
        if !fm.fileExists(atPath: new.path) {
            try? fm.createDirectory(at: new.deletingLastPathComponent(), withIntermediateDirectories: true)
            return (try? fm.moveItem(at: old, to: new)) != nil
        }
        var moved = false
        for name in (try? fm.contentsOfDirectory(atPath: old.path)) ?? [] {
            let from = old.appendingPathComponent(name)
            let to = new.appendingPathComponent(name)
            if fm.fileExists(atPath: to.path) {
                if isFolder(from) && isFolder(to) {
                    if merge(from, into: to) { moved = true }
                    continue
                }
                guard isEmptyFolder(to) else { continue }
                try? fm.removeItem(at: to)
            }
            if (try? fm.moveItem(at: from, to: to)) != nil { moved = true }
        }
        if ((try? fm.contentsOfDirectory(atPath: old.path)) ?? ["x"]).isEmpty { try? fm.removeItem(at: old) }
        return moved
    }

    static func isFolder(_ url: URL) -> Bool {
        var isDir: ObjCBool = false
        return FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir) && isDir.boolValue
    }

    static func isEmptyFolder(_ url: URL) -> Bool {
        guard isFolder(url) else { return false }
        return ((try? FileManager.default.contentsOfDirectory(atPath: url.path)) ?? ["x"]).isEmpty
    }
}
