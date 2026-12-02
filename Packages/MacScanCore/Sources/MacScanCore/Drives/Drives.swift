import Foundation

// The Drives section: every disk with its partitions and volumes, read from macOS's own `diskutil`,
// plus everyday actions (mount, eject, rename, First Aid) and erasing or partitioning external drives.
// The startup disk and internal disks can never be erased or partitioned.

public struct DriveVolume: Identifiable, Sendable, Equatable {
    public var id: String
    public var name: String
    /// "APFS", "ExFAT", "Mac OS Extended (Journaled)"…; empty when unknown.
    public var fileSystem: String
    public var mountPoint: String?
    public var capacity: Int64
    public var used: Int64?
    public var free: Int64?
    public var encrypted: Bool
    public var writable: Bool
    /// Parts of macOS (Preboot, Recovery, VM…), hidden unless asked for.
    public var isSystem: Bool

    public var isMounted: Bool { mountPoint?.isEmpty == false }
    public var isStartup: Bool { mountPoint == "/" || mountPoint == "/System/Volumes/Data" }
    public var usedFraction: Double? {
        guard let used, capacity > 0 else { return nil }
        return min(1, Double(used) / Double(capacity))
    }
    /// FAT and exFAT volumes can be repaired by First Aid only while unmounted; diskutil does that itself.
    public var canRename: Bool { isMounted && writable && !isSystem && !isStartup }
}

public struct DrivePartition: Identifiable, Sendable, Equatable {
    public var id: String
    public var name: String
    /// Partition type, e.g. "Apple_APFS", "Microsoft Basic Data", "EFI".
    public var content: String
    public var size: Int64
    /// One volume for a plain partition, several for an APFS container, none for EFI or empty space.
    public var volumes: [DriveVolume]
    /// The APFS container on this partition, like "disk3".
    public var container: String?

    public var isHidden: Bool { content == "EFI" || content.hasPrefix("Apple_APFS_") || content == "Apple_Boot" }
    public var title: String {
        if content == "EFI" { return "EFI (startup files)" }
        if content == "Apple_APFS_ISC" { return "System firmware" }
        if content == "Apple_APFS_Recovery" { return "Recovery" }
        if let main = volumes.first(where: { !$0.isSystem }) {
            return container != nil && volumes.filter({ !$0.isSystem }).count > 1 ? "APFS container" : main.name
        }
        return name.isEmpty ? id : name
    }
}

public struct DriveDisk: Identifiable, Sendable, Equatable {
    public var id: String
    public var name: String
    /// "USB", "Thunderbolt", "Apple Fabric", "Disk Image"…
    public var bus: String
    public var isInternal: Bool
    public var isDiskImage: Bool
    public var isEjectable: Bool
    public var writable: Bool
    public var solidState: Bool
    /// "Verified", "Failing", "Not Supported"…
    public var smart: String?
    /// "GUID", "MBR" or "" when there's no partition map.
    public var scheme: String
    public var size: Int64
    public var partitions: [DrivePartition]
    /// True when this disk holds the running macOS.
    public var holdsStartup: Bool

    public var allVolumes: [DriveVolume] { partitions.flatMap(\.volumes) }
    public var unallocated: Int64 { max(0, size - partitions.reduce(0) { $0 + $1.size }) }

    public var kind: String {
        if isDiskImage { return "Disk image" }
        if isInternal { return "Internal" }
        switch bus {
        case "USB": return "USB"
        case "Thunderbolt", "PCI-Express": return "Thunderbolt"
        case "SD", "Secure Digital": return "SD card"
        default: return bus.isEmpty ? "External" : bus
        }
    }

    /// Why this disk can't be erased or partitioned, or nil when it can.
    public var eraseBlocker: String? {
        if holdsStartup { return "This is the startup disk. macOS is running from it." }
        if isInternal { return "MacScan only erases external drives. Use Disk Utility for internal disks." }
        if !writable { return "This drive is read-only." }
        return nil
    }
}

public struct DriveReport: Sendable {
    public var disks: [DriveDisk]
    public var problem: String?

    public init(disks: [DriveDisk], problem: String? = nil) {
        self.disks = disks
        self.problem = problem
    }
}

// MARK: - Reading

public struct DriveReader: Sendable {
    public typealias Runner = InstallerOpener.Runner
    var run: Runner

    public init(run: @escaping Runner = SecurityPosture.systemRunner) { self.run = run }

    public func read() async -> DriveReport {
        guard let listText = await run("/usr/sbin/diskutil", ["list", "-plist"])?.text,
              let list = Self.plist(listText) else {
            return DriveReport(disks: [], problem: "diskutil didn't answer.")
        }
        // Details for every disk, partition and volume, a few at a time.
        let ids = Self.allIdentifiers(list) + ["/"]
        let texts = await withTaskGroup(of: (String, String?).self) { group in
            var result: [String: String] = [:]
            var pending = ids[...]
            func next() {
                guard let id = pending.popFirst() else { return }
                group.addTask { [run] in (id, await run("/usr/sbin/diskutil", ["info", "-plist", id])?.text) }
            }
            for _ in 0..<8 { next() }
            for await (id, text) in group {
                if let text { result[id] = text }
                next()
            }
            return result
        }
        let infos = texts.compactMapValues(Self.plist)
        return DriveReport(disks: Self.build(list: list, infos: infos))
    }

    static func plist(_ text: String) -> [String: Any]? {
        guard let start = text.range(of: "<?xml") else { return nil }
        return (try? PropertyListSerialization.propertyList(from: Data(text[start.lowerBound...].utf8), format: nil)) as? [String: Any]
    }

    static func allIdentifiers(_ list: [String: Any]) -> [String] {
        var ids: [String] = []
        for disk in list["AllDisksAndPartitions"] as? [[String: Any]] ?? [] {
            if let id = disk["DeviceIdentifier"] as? String { ids.append(id) }
            for p in disk["Partitions"] as? [[String: Any]] ?? [] { if let id = p["DeviceIdentifier"] as? String { ids.append(id) } }
            for v in disk["APFSVolumes"] as? [[String: Any]] ?? [] { if let id = v["DeviceIdentifier"] as? String { ids.append(id) } }
        }
        return ids
    }

    static let systemVolumeNames: Set<String> = ["Preboot", "Recovery", "VM", "Update", "iSCPreboot", "xART", "Hardware"]

    /// Puts `diskutil list` and the per-device `diskutil info` answers together. `infos["/"]` is the startup volume.
    static func build(list: [String: Any], infos: [String: [String: Any]]) -> [DriveDisk] {
        let entries = list["AllDisksAndPartitions"] as? [[String: Any]] ?? []
        // APFS containers by the partition they live on.
        var containers: [String: [String: Any]] = [:]
        for entry in entries {
            for store in entry["APFSPhysicalStores"] as? [[String: Any]] ?? [] {
                if let id = store["DeviceIdentifier"] as? String { containers[id] = entry }
            }
        }
        let startupStore = (infos["/"]?["APFSPhysicalStores"] as? [[String: Any]])?.first?["APFSPhysicalStore"] as? String
        let startupDisk = startupStore.flatMap { infos[$0]?["ParentWholeDisk"] as? String }
            ?? infos["/"]?["ParentWholeDisk"] as? String

        var disks: [DriveDisk] = []
        for entry in entries where entry["APFSPhysicalStores"] == nil {
            guard let id = entry["DeviceIdentifier"] as? String else { continue }
            let info = infos[id] ?? [:]
            var partitions: [DrivePartition] = []
            for p in entry["Partitions"] as? [[String: Any]] ?? [] {
                guard let pid = p["DeviceIdentifier"] as? String else { continue }
                let content = p["Content"] as? String ?? ""
                var partition = DrivePartition(id: pid, name: p["VolumeName"] as? String ?? "", content: content,
                                               size: int(p["Size"]), volumes: [], container: nil)
                if let container = containers[pid] {
                    partition.container = container["DeviceIdentifier"] as? String
                    partition.volumes = apfsVolumes(container, infos: infos)
                } else if let volume = plainVolume(p, info: infos[pid] ?? [:]) {
                    partition.volumes = [volume]
                }
                partitions.append(partition)
            }
            // A drive with no partition map: the whole disk is one volume (some USB sticks, CDs).
            if partitions.isEmpty, let volume = plainVolume(entry, info: info), !(entry["Content"] as? String ?? "").contains("partition_scheme") {
                partitions = [DrivePartition(id: id, name: volume.name, content: entry["Content"] as? String ?? "",
                                             size: int(entry["Size"]), volumes: [volume], container: nil)]
            }
            let content = entry["Content"] as? String ?? ""
            let scheme = content == "GUID_partition_scheme" ? "GUID" : content == "FDisk_partition_scheme" ? "MBR"
                : content == "Apple_partition_scheme" ? "Apple" : ""
            let media = (info["MediaName"] as? String).flatMap { $0.isEmpty ? nil : $0 }
            let registry = (info["IORegistryEntryName"] as? String)?.replacingOccurrences(of: " Media", with: "")
            let bus = info["BusProtocol"] as? String ?? ""
            disks.append(DriveDisk(
                id: id,
                name: [registry, media].compactMap { $0 }.max(by: { $0.count < $1.count }) ?? id,
                bus: bus,
                isInternal: info["Internal"] as? Bool ?? false,
                isDiskImage: bus == "Disk Image" || (info["VirtualOrPhysical"] as? String) == "Virtual",
                isEjectable: info["Ejectable"] as? Bool ?? false,
                writable: info["WritableMedia"] as? Bool ?? info["Writable"] as? Bool ?? false,
                solidState: info["SolidState"] as? Bool ?? false,
                smart: info["SMARTStatus"] as? String,
                scheme: scheme,
                size: int(entry["Size"]),
                partitions: partitions,
                holdsStartup: id == startupDisk))
        }
        // Startup disk first, then other internal disks, external drives, disk images.
        func rank(_ d: DriveDisk) -> Int { d.holdsStartup ? 0 : d.isInternal ? 1 : d.isDiskImage ? 3 : 2 }
        return disks.sorted { (rank($0), $0.id.count, $0.id) < (rank($1), $1.id.count, $1.id) }
    }

    static func plainVolume(_ entry: [String: Any], info: [String: Any]) -> DriveVolume? {
        let fs = info["FilesystemName"] as? String ?? info["FilesystemUserVisibleName"] as? String ?? ""
        let name = entry["VolumeName"] as? String ?? info["VolumeName"] as? String ?? ""
        guard !fs.isEmpty || !name.isEmpty, let id = entry["DeviceIdentifier"] as? String else { return nil }
        let capacity = int(info["TotalSize"] ?? entry["Size"])
        let free = info["FreeSpace"].map { int($0) }
        let mount = (entry["MountPoint"] as? String ?? info["MountPoint"] as? String).flatMap { $0.isEmpty ? nil : $0 }
        return DriveVolume(id: id, name: name.isEmpty ? "Untitled" : name, fileSystem: fs, mountPoint: mount,
                           capacity: capacity, used: mount != nil ? free.map { max(0, capacity - $0) } : nil,
                           free: mount != nil ? free : nil, encrypted: info["Encryption"] as? Bool ?? false,
                           writable: info["WritableVolume"] as? Bool ?? false,
                           isSystem: (entry["Content"] as? String) == "EFI")
    }

    static func apfsVolumes(_ container: [String: Any], infos: [String: [String: Any]]) -> [DriveVolume] {
        let raw = container["APFSVolumes"] as? [[String: Any]] ?? []
        let containerInternal = (container["OSInternal"] as? Bool) == true
        var volumes: [DriveVolume] = []
        for v in raw {
            guard let id = v["DeviceIdentifier"] as? String else { continue }
            // Snapshots (disk3s1s1) show up as their own entry; the volume takes the snapshot's mount point.
            if id.dropFirst(4).filter({ $0 == "s" }).count >= 2 { continue }
            let info = infos[id] ?? [:]
            let snapshotMount = raw.first { ($0["DeviceIdentifier"] as? String)?.hasPrefix(id + "s") == true }?["MountPoint"] as? String
            let mount = (v["MountPoint"] as? String ?? snapshotMount).flatMap { $0.isEmpty ? nil : $0 }
            let name = v["VolumeName"] as? String ?? id
            let free = info["APFSContainerFree"].map { int($0) }
            let used = int(v["CapacityInUse"])
            volumes.append(DriveVolume(
                id: id, name: name, fileSystem: info["FilesystemName"] as? String ?? "APFS", mountPoint: mount,
                capacity: int(v["Size"]), used: used > 0 ? used : nil, free: free,
                encrypted: info["Encryption"] as? Bool ?? false,
                writable: info["WritableVolume"] as? Bool ?? (mount != nil),
                isSystem: containerInternal || (v["OSInternal"] as? Bool) == true || systemVolumeNames.contains(name)))
        }
        return volumes
    }

    static func int(_ value: Any?) -> Int64 {
        (value as? NSNumber)?.int64Value ?? Int64(value as? Int ?? 0)
    }
}

// MARK: - Erase and partition choices

public enum DriveFormat: String, CaseIterable, Identifiable, Sendable {
    case apfs, macExtended, exfat, fat32

    public var id: String { rawValue }

    /// The name diskutil knows it by.
    public var personality: String {
        switch self {
        case .apfs: "APFS"
        case .macExtended: "JHFS+"
        case .exfat: "ExFAT"
        case .fat32: "MS-DOS FAT32"
        }
    }

    public var title: String {
        switch self {
        case .apfs: "APFS"
        case .macExtended: "Mac OS Extended (Journaled)"
        case .exfat: "ExFAT"
        case .fat32: "MS-DOS (FAT32)"
        }
    }

    public var hint: String {
        switch self {
        case .apfs: "Best for Macs on macOS 10.13 or newer, and for Time Machine. Windows can't read it."
        case .macExtended: "For older Macs. Windows can't read it."
        case .exfat: "Works on Mac and Windows. Good for big files and sharing drives."
        case .fat32: "Works almost everywhere (cameras, TVs, cars), but files can't be bigger than 4 GB."
        }
    }

    /// The format of an existing volume, for its naming rules; nil when unknown.
    public init?(fileSystem: String) {
        let fs = fileSystem.lowercased()
        if fs.hasPrefix("apfs") { self = .apfs }
        else if fs.contains("hfs") || fs.contains("mac os extended") { self = .macExtended }
        else if fs.contains("exfat") { self = .exfat }
        else if fs.contains("fat") || fs.contains("ms-dos") { self = .fat32 }
        else { return nil }
    }

    /// APFS needs a GUID partition map.
    public var needsGUID: Bool { self == .apfs }

    /// Why this name can't be used, or nil when it's fine.
    public func problem(withName name: String) -> String? {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        if trimmed.isEmpty { return "Type a name." }
        if trimmed.contains(":") || trimmed.contains("/") { return "Names can't contain : or /." }
        switch self {
        case .fat32:
            if trimmed.count > 11 { return "FAT32 names can be 11 characters at most." }
            let allowed = CharacterSet.uppercaseLetters.union(.decimalDigits).union(CharacterSet(charactersIn: " _-"))
            if trimmed.uppercased().unicodeScalars.contains(where: { !allowed.contains($0) || !$0.isASCII }) {
                return "FAT32 names can only use letters, numbers, spaces, - and _."
            }
        case .exfat:
            if trimmed.count > 15 { return "ExFAT names can be 15 characters at most." }
        default:
            if trimmed.count > 255 { return "That name is too long." }
        }
        return nil
    }

    /// FAT32 names are stored in capitals anyway.
    public func cleaned(_ name: String) -> String {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        return self == .fat32 ? trimmed.uppercased() : trimmed
    }
}

public enum PartitionScheme: String, CaseIterable, Identifiable, Sendable {
    case guid = "GPT", mbr = "MBR"
    public var id: String { rawValue }
    public var title: String { self == .guid ? "GUID Partition Map" : "Master Boot Record" }
    public var hint: String {
        self == .guid ? "The usual choice for Macs and newer PCs." : "For older PCs, cameras and devices that don't read GUID."
    }
}

public struct PartitionPlan: Sendable, Equatable {
    public struct Part: Sendable, Equatable {
        public var name: String
        public var format: DriveFormat
        public var size: Int64
        public init(name: String, format: DriveFormat, size: Int64) {
            self.name = name
            self.format = format
            self.size = size
        }
    }
    public var scheme: PartitionScheme
    public var parts: [Part]
    public init(scheme: PartitionScheme, parts: [Part]) {
        self.scheme = scheme
        self.parts = parts
    }

    public static let minimumSize: Int64 = 100_000_000

    /// Why this plan can't be used on a disk of `diskSize`, or nil when it's fine.
    public func problem(diskSize: Int64) -> String? {
        guard (1...4).contains(parts.count) else { return "Choose 1 to 4 partitions." }
        for (i, part) in parts.enumerated() {
            if let p = part.format.problem(withName: part.name) { return "Partition \(i + 1): \(p)" }
            if part.format.needsGUID && scheme != .guid { return "APFS needs the GUID Partition Map." }
            if part.size < Self.minimumSize { return "Partition \(i + 1) is too small (100 MB at least)." }
        }
        let names = parts.map { $0.name.trimmingCharacters(in: .whitespaces).lowercased() }
        if Set(names).count != names.count { return "Give each partition its own name." }
        if parts.reduce(0, { $0 + $1.size }) > diskSize { return "The partitions are bigger than the drive." }
        return nil
    }
}

// MARK: - Actions

public enum DriveAction: Sendable, Equatable {
    case mount(String)
    case unmount(String)
    case eject(String)
    case rename(String, to: String)
    case verify(String)
    case repair(String)
    case erase(String, format: DriveFormat, name: String, scheme: PartitionScheme)
    case partition(String, PartitionPlan)

    /// Erasing or partitioning: everything on the drive is lost.
    public var destroysData: Bool {
        switch self {
        case .erase, .partition: true
        default: false
        }
    }

    public var title: String {
        switch self {
        case .mount: "Mount"
        case .unmount: "Unmount"
        case .eject: "Eject"
        case .rename: "Rename"
        case .verify: "First Aid (check)"
        case .repair: "First Aid (repair)"
        case .erase: "Erase"
        case .partition: "Partition"
        }
    }

    /// The `diskutil` arguments for this action.
    public var arguments: [String] {
        switch self {
        case .mount(let id): ["mount", id]
        case .unmount(let id): ["unmount", id]
        case .eject(let id): ["eject", id]
        case .rename(let id, let name): ["rename", id, name]
        case .verify(let id): ["verifyVolume", id]
        case .repair(let id): ["repairVolume", id]
        case .erase(let id, let format, let name, let scheme):
            ["eraseDisk", format.personality, format.cleaned(name), scheme.rawValue, id]
        case .partition(let id, let plan):
            ["partitionDisk", id, String(plan.parts.count), plan.scheme.rawValue]
                + plan.parts.enumerated().flatMap { i, part in
                    // The last partition takes whatever is left.
                    [part.format.personality, part.format.cleaned(part.name), i == plan.parts.count - 1 ? "R" : "\(part.size)B"]
                }
        }
    }

    var target: String {
        switch self {
        case .mount(let id), .unmount(let id), .eject(let id), .rename(let id, _), .verify(let id), .repair(let id),
             .erase(let id, _, _, _), .partition(let id, _): id
        }
    }
}

public enum DriveError: Error, LocalizedError, Equatable {
    case notAllowed(String)
    case changed
    case failed(String)
    case cancelled

    public var errorDescription: String? {
        switch self {
        case .notAllowed(let why): why
        case .changed: "The drive changed since MacScan looked (it may have been unplugged). Check the list again and retry."
        case .failed(let why): why
        case .cancelled: "The password prompt was cancelled, so nothing was done."
        }
    }
}

/// Runs drive actions with `diskutil`. Before erasing or partitioning it asks macOS again about the drive,
/// so a drive that was swapped or unplugged in the meantime is never touched.
public struct DriveOperations: Sendable {
    public typealias LineRunner = @Sendable (String, [String], @escaping @Sendable (String) async -> Void) async throws -> PostureCommandOutput
    var run: LineRunner
    var reader: DriveReader
    var admin: any AdminRunner

    public init(run: @escaping LineRunner = DriveOperations.systemRun, reader: DriveReader = DriveReader(),
                admin: any AdminRunner = OsascriptAdminRunner()) {
        self.run = run
        self.reader = reader
        self.admin = admin
    }

    public static let systemRun: LineRunner = { tool, arguments, line in
        let result = try await ProcessRunner.run(URL(fileURLWithPath: tool), arguments, onStdoutLine: line)
        return PostureCommandOutput(exitCode: result.exitCode, text: result.stdout + result.stderr)
    }

    /// `disk` is the disk as MacScan showed it; required for erase and partition.
    public func perform(_ action: DriveAction, disk: DriveDisk?, output: @escaping @Sendable (String) async -> Void = { _ in }) async throws {
        if action.destroysData {
            guard let disk, disk.id == action.target else { throw DriveError.notAllowed("No drive chosen.") }
            if let blocker = disk.eraseBlocker { throw DriveError.notAllowed(blocker) }
            try await confirmUnchanged(disk)
        }
        let result: PostureCommandOutput
        do {
            result = try await run("/usr/sbin/diskutil", action.arguments, output)
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw DriveError.failed(error.localizedDescription)
        }
        if result.exitCode == 0 { return }
        let text = result.text.trimmingCharacters(in: .whitespacesAndNewlines)
        // Some repairs need root; ask once and run the same command as administrator.
        if Self.needsAdmin(text), !action.destroysData || disk != nil {
            let q = Uninstaller.shellQuote
            let command = (["/usr/sbin/diskutil"] + action.arguments).map(q).joined(separator: " ")
            do {
                let out = try await admin.run(script: command, prompt: "MacScan needs your password to \(action.title.lowercased()) this drive.")
                for line in out.split(separator: "\n") { await output(String(line)) }
                return
            } catch UninstallError.adminCancelled {
                throw DriveError.cancelled
            } catch {
                throw DriveError.failed(error.localizedDescription)
            }
        }
        throw DriveError.failed(Self.lastError(in: text) ?? "diskutil failed (code \(result.exitCode)).")
    }

    /// Reads the drive again and makes sure it's the same one and still allowed.
    func confirmUnchanged(_ disk: DriveDisk) async throws {
        let fresh = await reader.read()
        guard let now = fresh.disks.first(where: { $0.id == disk.id }) else { throw DriveError.changed }
        if let blocker = now.eraseBlocker { throw DriveError.notAllowed(blocker) }
        guard now.size == disk.size, now.name == disk.name, now.isInternal == disk.isInternal else { throw DriveError.changed }
    }

    static func needsAdmin(_ text: String) -> Bool {
        let t = text.lowercased()
        return t.contains("must be run as root") || t.contains("requires root") || t.contains("permission denied")
            || t.contains("not permitted") || t.contains("(-69888)")
    }

    /// diskutil puts the reason on its last "Error" line.
    static func lastError(in text: String) -> String? {
        let lines = text.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
        return lines.last(where: { $0.lowercased().contains("error") || $0.lowercased().contains("failed") }) ?? lines.last
    }
}
