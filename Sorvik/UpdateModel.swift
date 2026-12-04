import AppKit
import SorvikCore
import Observation

/// Looks for new Sorvik versions on GitHub and installs them.
@MainActor
@Observable
final class UpdateModel {
    enum Status: Equatable {
        case idle
        case checking
        case upToDate
        case available(ReleaseInfo)
        case installing(UpdateInstaller.Step, ReleaseInfo)
        case failed(String)
    }

    private(set) var status: Status = .idle
    /// The newest release found, kept while installing or after a failed install.
    private(set) var release: ReleaseInfo?
    var showSheet = false
    /// "Later" hides the banner until the next launch.
    var bannerDismissed = false

    let currentVersion = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
    /// Built on this Mac with a developer team (not a public release).
    let isDeveloperBuild = SelfSignature.teamID() != nil
    /// For developer builds: signs updates with the same certificate. Nil means this copy can't update itself.
    @ObservationIgnored private var resign: UpdateInstaller.Resign?
    private(set) var canUpdateHere = SelfSignature.teamID() == nil
    /// How far the update is, 0...1, while installing.
    private(set) var progress: Double = 0

    @ObservationIgnored private var timer: Timer?
    private let defaults = UserDefaults.standard
    private let lastCheckKey = "Sorvik.Update.lastCheck"
    private let notifiedKey = "Sorvik.Update.notifiedVersion"

    var showBanner: Bool { release != nil && !bannerDismissed && canUpdateHere }

    var isBusy: Bool {
        switch status {
        case .checking, .installing: true
        default: false
        }
    }

    /// Checks soon after launch and then every few hours (Sorvik can live in the menu bar for days).
    func startAutomaticChecks(enabled: Bool) {
        timer?.invalidate()
        timer = nil
        Task {
            if isDeveloperBuild && resign == nil {
                resign = await SelfSignature.resigner()
                canUpdateHere = resign != nil
                FileLogger.shared.info(canUpdateHere
                    ? "Updates for this copy get signed with its developer certificate"
                    : "Update checks: off for this copy (built on this Mac, its certificate isn't in the keychain)")
            }
            guard enabled, canUpdateHere, timer == nil else { return }
            timer = Timer.scheduledTimer(withTimeInterval: 6 * 3600, repeats: true) { [weak self] _ in
                Task { @MainActor in self?.checkIfDue() }
            }
            try? await Task.sleep(for: .seconds(15))
            checkIfDue()
        }
    }

    private func checkIfDue() {
        guard !isBusy, UpdateChecker.isDue(lastCheck: defaults.object(forKey: lastCheckKey) as? Date) else { return }
        check(manual: false)
    }

    /// Check for Updates… from the menu or Settings: shows the sheet with the result.
    func checkNow() {
        showSheet = true
        check(manual: true)
    }

    private func check(manual: Bool) {
        guard !isBusy, let current = AppVersion(currentVersion) else { return }
        if manual { status = .checking }
        Task {
            do {
                let found = try await UpdateChecker().newer(than: current)
                defaults.set(Date(), forKey: lastCheckKey)
                release = found
                if let found {
                    status = .available(found)
                    FileLogger.shared.info("Update available: \(found.version)")
                    if !manual, !showSheet, defaults.string(forKey: notifiedKey) != found.version.description {
                        defaults.set(found.version.description, forKey: notifiedKey)
                        await UpdateAlert.post(version: found.version.description)
                    }
                } else {
                    status = manual ? .upToDate : .idle
                    FileLogger.shared.info("Update check: \(currentVersion) is the latest")
                }
            } catch {
                FileLogger.shared.info("Update check failed: \(error.localizedDescription)")
                // Quiet when automatic: being offline isn't worth a message.
                status = manual ? .failed(error.localizedDescription) : .idle
            }
        }
    }

    /// Downloads, checks and installs the update, then restarts Sorvik.
    func install() {
        guard let release, !isBusy, let current = AppVersion(currentVersion) else { return }
        let app = Bundle.main.bundleURL
        if app.path.contains("/AppTranslocation/") {
            status = .failed("macOS is running Sorvik from a temporary place. Move Sorvik to the Applications folder, open it from there and try again.")
            return
        }
        status = .installing(.downloading, release)
        progress = 0
        FileLogger.shared.info("Installing update \(release.version)")
        Task {
            do {
                let installer = UpdateInstaller(currentApp: app, bundleID: Bundle.main.bundleIdentifier ?? "com.local.Sorvik",
                                                currentVersion: current, resign: resign)
                let target = try await installer.install(release) { step in
                    Task { @MainActor [weak self] in self?.status = .installing(step, release) }
                } progress: { value in
                    Task { @MainActor [weak self] in if let self, value > self.progress { self.progress = value } }
                }
                FileLogger.shared.info("Update \(release.version) installed at \(target.path), restarting")
                relaunch(target)
            } catch {
                FileLogger.shared.info("Update failed: \(error.localizedDescription)")
                status = .failed(error.localizedDescription)
            }
        }
    }

    func openReleasePage() {
        if let release { NSWorkspace.shared.open(release.page) }
        else { NSWorkspace.shared.open(URL(string: "https://github.com/\(UpdateChecker.repo)/releases/latest")!) }
    }

    /// Opens the new copy once this one has quit.
    private func relaunch(_ app: URL) {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/bin/sh")
        task.arguments = ["-c", "while kill -0 \"$1\" 2>/dev/null; do sleep 0.2; done; /usr/bin/open \"$2\"", "sh",
                          String(ProcessInfo.processInfo.processIdentifier), app.path]
        do {
            try task.run()
        } catch {
            status = .failed("The update is installed. Quit and open Sorvik again to use it.")
            return
        }
        // macOS cancels quitting while a window has a sheet open, so close the update sheet first
        showSheet = false
        Task { @MainActor in
            for _ in 0..<20 where NSApp.windows.contains(where: { $0.attachedSheet != nil }) {
                try? await Task.sleep(for: .milliseconds(100))
            }
            NSApp.terminate(nil)
            // still running means the quit was cancelled; the new copy is already in place, so just go
            try? await Task.sleep(for: .seconds(3))
            FileLogger.shared.info("Quit was cancelled after the update, exiting")
            exit(0)
        }
    }
}
