import SorvikCore
import SwiftUI

/// A thin bar on top of the window when a new version is out.
struct UpdateBanner: View {
    @Environment(AppState.self) private var state

    var body: some View {
        if let release = state.updates.release, state.updates.showBanner {
            HStack(spacing: 10) {
                Image(systemName: "arrow.down.app.fill").foregroundStyle(.blue).font(.title3)
                Text("Sorvik \(release.version.description) is available").fontWeight(.semibold)
                Text("You have \(state.updates.currentVersion).").foregroundStyle(.secondary)
                Spacer()
                Button("Later") { state.updates.bannerDismissed = true }
                    .buttonStyle(.glass)
                Button("See What's New") { state.updates.showSheet = true }
                    .buttonStyle(.glassProminent)
            }
            .controlSize(.small)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .glassCard(tint: .blue, radius: 14)
            .padding(.horizontal, 16)
            .padding(.top, 8)
        }
    }
}

struct UpdateSheet: View {
    @Environment(AppState.self) private var state
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let updates = state.updates
        VStack(alignment: .leading, spacing: 14) {
            header(updates)

            if case .installing = updates.status {
                ProgressView(value: updates.progress)
                    .progressViewStyle(.linear)
                    .animation(.easeOut(duration: 0.2), value: updates.progress)
            }

            if let release = updates.release, !isPlainStatus(updates.status) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(Array(lines(release.whatsNew).enumerated()), id: \.offset) { _, line in
                            Text(line).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
                    .padding(12)
                }
                .frame(maxHeight: 220)
                .glassCard(radius: 12)

                if updates.isDeveloperBuild && updates.canUpdateHere {
                    Label("This copy is signed with your developer certificate. The update gets the same signature, so Full Disk Access stays on. macOS may ask once to let codesign use the certificate.",
                          systemImage: "checkmark.shield.fill")
                        .font(.callout).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                } else if updates.isDeveloperBuild {
                    Label("This copy was built on this Mac and its certificate isn't in your keychain, so Sorvik won't replace it. Get the new version from the release page.",
                          systemImage: "hammer.fill")
                        .font(.callout).foregroundStyle(.secondary)
                } else {
                    Label("After the update, turn Full Disk Access on again for Sorvik in System Settings. macOS asks for this after every update of a free build.",
                          systemImage: "lock.shield")
                        .font(.callout).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            if case .failed(let message) = updates.status {
                Label(message, systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if state.isScanning, updates.release != nil, updates.canUpdateHere {
                Label("Finish or cancel the scan first. Updating restarts Sorvik.", systemImage: "info.circle")
                    .font(.callout).foregroundStyle(.secondary)
            }

            HStack {
                Toggle("Check for updates automatically", isOn: Binding(
                    get: { state.settings.checkForUpdates },
                    set: { state.settings.checkForUpdates = $0 }))
                    .toggleStyle(.checkbox)
                    .font(.callout)
                    .disabled(!updates.canUpdateHere)
                Spacer()
                buttons(updates)
            }
        }
        .padding(22)
        .frame(width: 520)
    }

    @ViewBuilder private func header(_ updates: UpdateModel) -> some View {
        switch updates.status {
        case .checking:
            SheetHeader(symbol: "arrow.triangle.2.circlepath", color: .blue, title: "Checking for updates…",
                        subtitle: "Asking GitHub for the latest version.", isBusy: true)
        case .upToDate:
            SheetHeader(symbol: "checkmark.seal.fill", color: .green, title: "Sorvik is up to date",
                        subtitle: "You have the latest version, \(updates.currentVersion).")
        case .installing(let step, let release):
            SheetHeader(symbol: "arrow.down.app.fill", color: .blue, title: "Updating to \(release.version.description)…",
                        subtitle: stepText(step), isBusy: true)
        case .failed where updates.release == nil:
            SheetHeader(symbol: "exclamationmark.triangle.fill", color: .orange, title: "Couldn't check for updates")
        default:
            if let release = updates.release {
                SheetHeader(symbol: "arrow.down.app.fill", color: .blue, title: "Sorvik \(release.version.description) is available",
                            subtitle: "You have \(updates.currentVersion). Here's what's new:")
            } else {
                SheetHeader(symbol: "arrow.triangle.2.circlepath", color: .blue, title: "Check for updates",
                            subtitle: "You have version \(updates.currentVersion).")
            }
        }
    }

    @ViewBuilder private func buttons(_ updates: UpdateModel) -> some View {
        let installing = if case .installing = updates.status { true } else { false }
        Button(updates.release == nil ? "Close" : "Later") { dismiss() }
            .buttonStyle(.glass)
            .keyboardShortcut(.cancelAction)
            .disabled(installing)
        if updates.release != nil {
            if !updates.canUpdateHere {
                Button("Open Release Page") { updates.openReleasePage() }
                    .buttonStyle(.glassProminent)
            } else {
                Button("Update Now") { updates.install() }
                    .buttonStyle(.glassProminent)
                    .keyboardShortcut(.defaultAction)
                    .disabled(updates.isBusy || state.isScanning)
            }
        } else if case .failed = updates.status {
            Button("Try Again") { updates.checkNow() }
                .buttonStyle(.glassProminent)
        }
    }

    private func stepText(_ step: UpdateInstaller.Step) -> String {
        switch step {
        case .downloading: "Downloading… \(min(100, Int(state.updates.progress / 0.8 * 100)))%"
        case .checking: "Checking the download…"
        case .installing: "Installing. Sorvik restarts when it's done."
        }
    }

    private func isPlainStatus(_ status: UpdateModel.Status) -> Bool {
        status == .checking || status == .upToDate
    }

    /// Release notes are Markdown: keep bold and links, turn "- " into bullets.
    private func lines(_ text: String) -> [AttributedString] {
        text.components(separatedBy: "\n").compactMap { raw in
            var line = raw.trimmingCharacters(in: .whitespaces)
            guard !line.isEmpty else { return nil }
            if line.hasPrefix("- ") || line.hasPrefix("* ") { line = "•  " + line.dropFirst(2) }
            if line.hasPrefix("#") { line = "**" + line.drop(while: { $0 == "#" || $0 == " " }) + "**" }
            return (try? AttributedString(markdown: line)) ?? AttributedString(line)
        }
    }
}
