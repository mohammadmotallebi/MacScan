import AppKit
import MacScanCore
import Observation

/// State for the System section: this Mac's hardware and connections. Read-only.
@MainActor
@Observable
final class SystemInfoModel {
    private(set) var report: SystemInfoReport?
    private(set) var isChecking = false
    /// The serial number stays hidden until clicked, so it doesn't show in screenshots.
    var showSerial = false
    /// Shows Bluetooth devices that are paired but not connected.
    var showPaired = false

    enum SpeedTestState {
        case running(DriveSpeedTest.Phase, Double)
        case done(DriveSpeedResult)
        case failed(String)
    }

    /// Speed test state per drive, by mount point.
    private(set) var speedTests: [String: SpeedTestState] = [:]
    private(set) var testingDrive: String?
    @ObservationIgnored private var speedTask: Task<Void, Never>?

    /// Writes a test file to the drive, reads it back and deletes it. One drive at a time.
    func testSpeed(_ disk: DiskVolume) {
        guard testingDrive == nil else { return }
        let mount = disk.mountPoint
        testingDrive = mount
        speedTests[mount] = .running(.writing, 0)
        FileLogger.shared.info("Speed test started: \(disk.name)")
        speedTask = Task {
            do {
                let result = try await DriveSpeedTest().run(in: URL(fileURLWithPath: mount)) { phase, fraction in
                    Task { @MainActor [weak self] in
                        guard let self, self.testingDrive == mount else { return }
                        self.speedTests[mount] = .running(phase, fraction)
                    }
                }
                speedTests[mount] = .done(result)
                FileLogger.shared.info(String(format: "Speed test %@: write %.0f MB/s, read %.0f MB/s", disk.name, result.writeMBps, result.readMBps))
            } catch is CancellationError {
                speedTests[mount] = nil
            } catch {
                speedTests[mount] = .failed(error.localizedDescription)
                FileLogger.shared.info("Speed test \(disk.name) failed: \(error.localizedDescription)")
            }
            testingDrive = nil
            speedTask = nil
        }
    }

    func cancelSpeedTest() {
        speedTask?.cancel()
    }

    func refresh() {
        guard !isChecking else { return }
        isChecking = true
        Task {
            let result = await Task.detached { await SystemInfoScanner().scan() }.value
            report = result
            isChecking = false
            FileLogger.shared.info("System info: \(result.disks.count) disks, \(result.usb.count) USB, \(result.notes.count) notes\(result.problem.map { ", problem: \($0)" } ?? "")")
        }
    }

    func copyReport() {
        guard let report else { return }
        copy(report.text)
    }

    func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

    func reveal(_ disk: DiskVolume) {
        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: disk.mountPoint)])
    }

    func openSettings(_ pane: String) {
        if let url = URL(string: "x-apple.systempreferences:\(pane)") { NSWorkspace.shared.open(url) }
    }
}
