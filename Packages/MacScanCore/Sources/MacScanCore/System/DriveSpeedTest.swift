import Darwin
import Foundation

/// A link speed like "5 Gb/s" or "480 Mb/s", and what a drive can really get through it.
public struct LinkSpeed: Sendable, Equatable {
    public var megabits: Double

    public init(megabits: Double) { self.megabits = megabits }

    /// "5 Gb/s", "480 Mb/s", "Up to 40 Gb/s" → link speed.
    public static func parse(_ text: String?) -> LinkSpeed? {
        guard let text = text?.lowercased() else { return nil }
        let pattern = #/([0-9]+(?:\.[0-9]+)?)\s*([gm])b\/s/#
        guard let match = text.firstMatch(of: pattern), let value = Double(match.1) else { return nil }
        return LinkSpeed(megabits: match.2 == "g" ? value * 1000 : value)
    }

    /// Roughly the most a drive gets through this link after protocol overhead, in MB/s.
    public var practicalMBps: Double {
        megabits <= 480 ? 40 : megabits / 8 * 0.8
    }

    public var isUSB2OrSlower: Bool { megabits <= 480 }
}

public struct DriveSpeedResult: Sendable, Equatable {
    public var writeMBps: Double
    public var readMBps: Double
    public var bytes: Int64
    public var testedAt: Date

    public init(writeMBps: Double, readMBps: Double, bytes: Int64, testedAt: Date = Date()) {
        self.writeMBps = writeMBps
        self.readMBps = readMBps
        self.bytes = bytes
        self.testedAt = testedAt
    }

    public enum Verdict: Sendable, Equatable {
        /// Close to the most the link allows.
        case linkLimit
        /// The connection is USB 2, which caps any drive.
        case slowLink
        /// Well under what the link allows: the drive itself is the limit.
        case driveLimit
        case unknown
    }

    public func verdict(link: LinkSpeed?) -> Verdict {
        guard let link else { return .unknown }
        if link.isUSB2OrSlower { return .slowLink }
        return max(readMBps, writeMBps) >= link.practicalMBps * 0.6 ? .linkLimit : .driveLimit
    }

    public func advice(link: LinkSpeed?) -> String {
        switch verdict(link: link) {
        case .linkLimit:
            "As fast as this connection allows."
        case .slowLink:
            "It's connected at USB 2 speed, which caps it at about 40 MB/s. A USB 3 cable or port, or plugging in directly instead of through a hub, can make it much faster."
        case .driveLimit:
            "The connection can carry about \(Int(link?.practicalMBps ?? 0)) MB/s, so the drive itself is the limit. That's normal for hard disks and cheap flash drives."
        case .unknown:
            "MacScan doesn't know this connection's top speed."
        }
    }
}

public enum DriveSpeedTestError: LocalizedError, Equatable {
    case readOnly
    case notEnoughSpace
    case failed(String)

    public var errorDescription: String? {
        switch self {
        case .readOnly: "This drive is read-only, so MacScan can't write a test file to it."
        case .notEnoughSpace: "The drive needs at least 300 MB free for the test."
        case .failed(let message): message
        }
    }
}

/// Measures how fast a drive really writes and reads. It writes one hidden test file to the drive,
/// reads it back, and always deletes it. The Mac's cache is skipped, so the numbers are the drive's own.
public struct DriveSpeedTest: Sendable {
    public enum Phase: Sendable { case writing, reading }

    /// Stop writing after this long or this many bytes, whichever comes first.
    var maxSeconds: Double
    var maxBytes: Int64
    var minFree: Int64
    var chunk: Int

    public init(maxSeconds: Double = 8, maxBytes: Int64 = 1 << 30, minFree: Int64 = 300 << 20, chunk: Int = 8 << 20) {
        self.maxSeconds = maxSeconds
        self.maxBytes = maxBytes
        self.minFree = minFree
        self.chunk = chunk
    }

    public static func testFileName() -> String { ".MacScan-speed-test-\(UUID().uuidString)" }

    /// `progress` gets the phase and 0…1. Throws `CancellationError` when the task is cancelled; the file is removed either way.
    public func run(in folder: URL, progress: @escaping @Sendable (Phase, Double) -> Void = { _, _ in }) async throws -> DriveSpeedResult {
        // A detached task doesn't see the caller's cancel, so pass it on by hand.
        let stop = StopFlag()
        return try await withTaskCancellationHandler {
            try await Task.detached(priority: .userInitiated) {
                try self.runBlocking(in: folder, stop: stop, progress: progress)
            }.value
        } onCancel: {
            stop.set()
        }
    }

    func runBlocking(in folder: URL, stop: StopFlag, progress: @Sendable (Phase, Double) -> Void) throws -> DriveSpeedResult {
        let values = try? folder.resourceValues(forKeys: [.volumeIsReadOnlyKey, .volumeAvailableCapacityKey])
        if values?.volumeIsReadOnly == true { throw DriveSpeedTestError.readOnly }
        if let free = values?.volumeAvailableCapacity, Int64(free) < minFree { throw DriveSpeedTestError.notEnoughSpace }
        // Never use more than half the free space.
        let limit = values?.volumeAvailableCapacity.map { min(maxBytes, Int64($0) / 2) } ?? maxBytes
        var lastReport = Date.distantPast
        func report(_ phase: Phase, _ fraction: Double) {
            let now = Date()
            guard fraction >= 1 || now.timeIntervalSince(lastReport) >= 0.1 else { return }
            lastReport = now
            progress(phase, fraction)
        }

        let file = folder.appendingPathComponent(Self.testFileName())
        defer { unlink(file.path) }

        // Random data, so drives that compress can't cheat.
        var buffer = [UInt8](repeating: 0, count: chunk)
        buffer.withUnsafeMutableBytes { arc4random_buf($0.baseAddress, $0.count) }

        // Write
        let out = open(file.path, O_CREAT | O_WRONLY | O_TRUNC, 0o600)
        guard out >= 0 else {
            throw errno == EROFS || errno == EACCES ? DriveSpeedTestError.readOnly : DriveSpeedTestError.failed("Couldn't create the test file (\(String(cString: strerror(errno)))).")
        }
        _ = fcntl(out, F_NOCACHE, 1)
        var written: Int64 = 0
        let writeStart = Date()
        do {
            defer { close(out) }
            while written < limit && Date().timeIntervalSince(writeStart) < maxSeconds {
                if stop.isSet { throw CancellationError() }
                let count = buffer.withUnsafeBytes { write(out, $0.baseAddress, $0.count) }
                guard count > 0 else {
                    throw DriveSpeedTestError.failed("Writing failed (\(String(cString: strerror(errno)))).")
                }
                written += Int64(count)
                report(.writing, min(1, max(Double(written) / Double(limit), Date().timeIntervalSince(writeStart) / maxSeconds)))
            }
            // Wait until the data is really on the drive, not just in its queue.
            if fcntl(out, F_FULLFSYNC) != 0 { fsync(out) }
        }
        let writeTime = Date().timeIntervalSince(writeStart)

        // Read
        let input = open(file.path, O_RDONLY)
        guard input >= 0 else { throw DriveSpeedTestError.failed("Couldn't read the test file back.") }
        defer { close(input) }
        _ = fcntl(input, F_NOCACHE, 1)
        var read: Int64 = 0
        let readStart = Date()
        while read < written {
            if stop.isSet { throw CancellationError() }
            let count = buffer.withUnsafeMutableBytes { Darwin.read(input, $0.baseAddress, $0.count) }
            guard count > 0 else { break }
            read += Int64(count)
            report(.reading, Double(read) / Double(written))
        }
        let readTime = Date().timeIntervalSince(readStart)

        let mb = 1_000_000.0
        return DriveSpeedResult(writeMBps: Double(written) / mb / max(writeTime, 0.001),
                                readMBps: Double(read) / mb / max(readTime, 0.001),
                                bytes: written)
    }
}

final class StopFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var value = false
    func set() { lock.withLock { value = true } }
    var isSet: Bool { lock.withLock { value } }
}
