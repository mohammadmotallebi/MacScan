import AppKit
import MacScanCore
import Observation

/// State for the Drives section: disks, partitions and volumes, plus mount, eject, rename,
/// First Aid, erase and partition. Erase and partition only work on external drives.
@MainActor
@Observable
final class DrivesModel {
    private(set) var report: DriveReport?
    private(set) var isChecking = false
    var showDiskImages = false
    var showSystemParts = false

    /// The action running now, and the disk or volume it works on.
    private(set) var running: (action: DriveAction, target: String)?
    /// diskutil's output for the last action.
    private(set) var output: [String] = []
    /// What happened with the last action, shown under the list.
    private(set) var result: (ok: Bool, text: String)?

    enum Sheet: Identifiable {
        case erase(DriveDisk)
        case partition(DriveDisk)
        case rename(DriveVolume)

        var id: String {
            switch self {
            case .erase(let d): "erase-\(d.id)"
            case .partition(let d): "partition-\(d.id)"
            case .rename(let v): "rename-\(v.id)"
            }
        }
    }

    var sheet: Sheet?

    @ObservationIgnored private var observers: [NSObjectProtocol] = []
    @ObservationIgnored private var refreshTask: Task<Void, Never>?

    var disks: [DriveDisk] {
        (report?.disks ?? []).filter { showDiskImages || !$0.isDiskImage }
    }

    var hiddenImageCount: Int { (report?.disks ?? []).filter(\.isDiskImage).count }

    func refresh() {
        guard !isChecking else { return }
        isChecking = true
        Task {
            let fresh = await Task.detached { await DriveReader().read() }.value
            report = fresh
            isChecking = false
            FileLogger.shared.info("Drives: \(fresh.disks.count) disks\(fresh.problem.map { ", problem: \($0)" } ?? "")")
        }
    }

    /// Reads the list again when a drive is plugged in, unplugged, mounted or ejected.
    func watchDrives() {
        guard observers.isEmpty else { return }
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didMountNotification, NSWorkspace.didUnmountNotification, NSWorkspace.didRenameVolumeNotification] {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in self?.refreshSoon() }
            })
        }
    }

    private func refreshSoon() {
        guard report != nil, running == nil else { return }
        refreshTask?.cancel()
        refreshTask = Task {
            try? await Task.sleep(for: .milliseconds(700))
            guard !Task.isCancelled else { return }
            refresh()
        }
    }

    func perform(_ action: DriveAction, disk: DriveDisk? = nil, target: String) {
        guard running == nil else { return }
        running = (action, target)
        output = []
        result = nil
        FileLogger.shared.info("Drives: \(action.title) \(target)")
        Task {
            do {
                try await DriveOperations().perform(action, disk: disk) { line in
                    await MainActor.run { [weak self] in self?.output.append(line) }
                }
                result = (true, Self.doneText(action))
            } catch {
                result = (false, error.localizedDescription)
                FileLogger.shared.info("Drives: \(action.title) \(target) failed: \(error.localizedDescription)")
            }
            running = nil
            refresh()
        }
    }

    func clearResult() {
        result = nil
        output = []
    }

    private static func doneText(_ action: DriveAction) -> String {
        switch action {
        case .mount: "Mounted."
        case .unmount: "Unmounted."
        case .eject: "Ejected. You can unplug the drive now."
        case .rename(_, let name): "Renamed to \(name)."
        case .verify: "First Aid found no problems."
        case .repair: "First Aid finished."
        case .erase: "Erased."
        case .partition: "Partitioned."
        }
    }

    func isRunning(on id: String) -> Bool { running?.target == id }

    func open(_ volume: DriveVolume) {
        guard let mount = volume.mountPoint else { return }
        NSWorkspace.shared.open(URL(fileURLWithPath: mount))
    }

    func openDiskUtility() {
        NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Utilities/Disk Utility.app"))
    }
}
