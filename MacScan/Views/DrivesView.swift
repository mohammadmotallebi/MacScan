import MacScanCore
import SwiftUI

/// The Drives section: every disk with its partitions and volumes, and what you can do with them.
struct DrivesView: View {
    @Environment(AppState.self) private var state

    var body: some View {
        @Bindable var model = state.drives
        VStack(spacing: 0) {
            header(model)
            Divider()
            if let report = model.report, report.problem == nil {
                content(model)
            } else if let problem = model.report?.problem {
                SectionEmptyState(symbol: "exclamationmark.triangle.fill", color: .orange, title: "Couldn't read your drives",
                                  message: problem, buttonTitle: "Try Again", action: { model.refresh() })
            } else {
                SectionEmptyState(symbol: "externaldrive.fill", color: .mint,
                                  title: model.isChecking ? "Reading drives…" : "Drives",
                                  message: "See your disks and their partitions. Mount, eject, rename, check with First Aid, and erase or partition external drives.",
                                  isBusy: model.isChecking, buttonTitle: "Show Drives", action: { model.refresh() })
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .navigationTitle("Drives")
        .task {
            model.watchDrives()
            if model.report == nil { model.refresh() }
        }
        .sheet(item: $model.sheet) { sheet in
            switch sheet {
            case .erase(let disk): EraseSheet(disk: disk)
            case .partition(let disk): PartitionSheet(disk: disk)
            case .rename(let volume): RenameSheet(volume: volume)
            }
        }
    }

    // MARK: Header

    private func header(_ model: DrivesModel) -> some View {
        let disks = model.report?.disks.filter { !$0.isDiskImage } ?? []
        let external = disks.filter { !$0.isInternal }.count
        var chips: [CountChip] = []
        if model.report != nil {
            chips.append(CountChip(symbol: "internaldrive.fill", text: "\(disks.count - external) internal", color: .blue))
            chips.append(CountChip(symbol: "externaldrive.fill", text: "\(external) external", color: .mint, dimmed: external == 0))
            let failing = disks.filter { $0.smart.map { !["Verified", "Not Supported"].contains($0) } ?? false }.count
            if failing > 0 {
                chips.append(CountChip(symbol: "exclamationmark.triangle.fill", text: "\(failing) failing", color: .red))
            }
        }
        return SectionHeader(title: "Drives", subtitle: model.report == nil ? (model.isChecking ? "Reading…" : "Not checked yet")
                                : "Disks, partitions and volumes. Erase and partition work on external drives only.",
                             symbol: "externaldrive.fill", color: .mint, chips: chips, isBusy: model.isChecking) {
            Button {
                model.openDiskUtility()
            } label: {
                Label("Disk Utility", systemImage: "arrow.up.forward.app")
            }
            .help("Open Apple's Disk Utility")
            Button {
                model.refresh()
            } label: {
                Label("Check Again", systemImage: "arrow.clockwise")
            }
            .disabled(model.isChecking || model.running != nil)
        }
    }

    // MARK: Content

    private func content(_ model: DrivesModel) -> some View {
        @Bindable var model = model
        return ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if model.running != nil || model.result != nil { activity(model) }
                ForEach(model.disks) { disk in
                    DiskCard(disk: disk, showSystemParts: model.showSystemParts)
                }
                HStack(spacing: 18) {
                    Toggle("Show disk images (\(model.hiddenImageCount))", isOn: $model.showDiskImages)
                        .help("Mounted .dmg files and simulator images")
                    Toggle("Show macOS parts", isOn: $model.showSystemParts)
                        .help("Preboot, Recovery, VM and other hidden parts macOS uses")
                }
                .toggleStyle(.checkbox)
                .font(.callout)
                .padding(.horizontal, 4)
            }
            .padding(20)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 0) {
                Divider()
                SectionFootnote(text: "MacScan uses macOS's own diskutil. Your startup disk and internal disks can't be erased or partitioned here.")
            }
        }
    }

    private func activity(_ model: DrivesModel) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                if let running = model.running {
                    ProgressView().controlSize(.small)
                    Text("\(running.action.title) \(running.target)…").font(.callout.weight(.semibold))
                } else if let result = model.result {
                    Image(systemName: result.ok ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                        .foregroundStyle(result.ok ? .green : .orange)
                    Text(result.text).font(.callout.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
                if model.running == nil {
                    Button("Done") { model.clearResult() }.buttonStyle(.glass)
                }
            }
            if !model.output.isEmpty {
                CodeBox {
                    ScrollView {
                        Text(model.output.suffix(200).joined(separator: "\n"))
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(maxHeight: 140)
                    .defaultScrollAnchor(.bottom)
                }
            }
        }
        .padding(14)
        .glassCard(tint: model.result.map { $0.ok ? Color.green : .orange }, radius: 16)
    }
}

// MARK: - Disk card

private struct DiskCard: View {
    @Environment(AppState.self) private var state
    let disk: DriveDisk
    let showSystemParts: Bool

    private var model: DrivesModel { state.drives }
    private var visibleParts: [DrivePartition] {
        disk.partitions.filter { showSystemParts || !$0.isHidden }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 12) {
                IconTile(symbol: symbol, color: color, size: 38)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(disk.name).font(.headline)
                        if disk.holdsStartup {
                            Text("Startup disk").font(.caption.weight(.medium))
                                .padding(.horizontal, 6).padding(.vertical, 2)
                                .background(.blue.opacity(0.15), in: Capsule())
                        }
                    }
                    Text(details).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                if model.isRunning(on: disk.id) { ProgressView().controlSize(.small) }
                actions
            }
            PartitionBar(disk: disk, parts: disk.partitions.filter { !$0.isHidden || showSystemParts })
            if visibleParts.isEmpty && disk.partitions.isEmpty {
                Text("No partitions. Erase the drive to use it.").font(.callout).foregroundStyle(.secondary)
            }
            ForEach(visibleParts) { part in
                let volumes = part.volumes.filter { showSystemParts || !$0.isSystem }
                if volumes.isEmpty {
                    PartitionRow(part: part)
                } else {
                    ForEach(volumes) { VolumeRow(volume: $0, container: part.container) }
                }
            }
            if disk.unallocated > 1_000_000_000 {
                Label("\(Drives.bytes(disk.unallocated)) not used by any partition", systemImage: "square.dashed")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 16)
    }

    private var symbol: String {
        if disk.isDiskImage { return "opticaldiscdrive.fill" }
        if disk.isInternal { return "internaldrive.fill" }
        if disk.kind == "SD card" { return "sdcard.fill" }
        return "externaldrive.fill"
    }

    private var color: Color {
        if let smart = disk.smart, !["Verified", "Not Supported"].contains(smart) { return .red }
        return disk.isDiskImage ? .gray : disk.isInternal ? .blue : .mint
    }

    private var details: String {
        var parts = [disk.kind, Drives.bytes(disk.size)]
        if !disk.scheme.isEmpty { parts.append(disk.scheme == "MBR" ? "Master Boot Record" : disk.scheme == "GUID" ? "GUID Partition Map" : disk.scheme) }
        if disk.solidState { parts.append("SSD") }
        if let smart = disk.smart, smart != "Not Supported" { parts.append("Health: \(smart)") }
        parts.append(disk.id)
        return parts.joined(separator: " · ")
    }

    @ViewBuilder private var actions: some View {
        let busy = model.running != nil
        HStack(spacing: 8) {
            if disk.isEjectable && !disk.holdsStartup {
                Button {
                    model.perform(.eject(disk.id), target: disk.id)
                } label: {
                    Label("Eject", systemImage: "eject.fill")
                }
                .help("Unmount every volume so the drive can be unplugged")
                .disabled(busy)
            }
            Menu {
                Button("Erase…") { model.sheet = .erase(disk) }
                Button("Partition…") { model.sheet = .partition(disk) }
            } label: {
                Label("Erase", systemImage: "eraser.fill")
            }
            .menuIndicator(.visible)
            .fixedSize()
            .disabled(busy || disk.eraseBlocker != nil)
            .help(disk.eraseBlocker ?? "Erase the whole drive or split it into partitions")
        }
        .buttonStyle(.glass)
    }
}

/// One bar for the disk, a segment per partition, sized by space.
private struct PartitionBar: View {
    let disk: DriveDisk
    let parts: [DrivePartition]

    private static let colors: [Color] = [.blue, .mint, .purple, .orange, .pink, .teal]

    var body: some View {
        GeometryReader { geo in
            HStack(spacing: 2) {
                ForEach(Array(parts.enumerated()), id: \.element.id) { index, part in
                    let fraction = disk.size > 0 ? Double(part.size) / Double(disk.size) : 0
                    let tint = part.isHidden ? Color.gray : Self.colors[index % Self.colors.count]
                    ZStack(alignment: .leading) {
                        Rectangle().fill(tint.opacity(0.25))
                        if let used = usedFraction(part) {
                            Rectangle().fill(tint.gradient).frame(width: max(0, geo.size.width * fraction - 2) * used)
                        }
                    }
                    .frame(width: max(3, geo.size.width * fraction - 2))
                    .help("\(part.title): \(Drives.bytes(part.size))")
                }
                Spacer(minLength: 0)
            }
        }
        .frame(height: 14)
        .background(.quaternary.opacity(0.6))
        .clipShape(.rect(cornerRadius: 5))
    }

    private func usedFraction(_ part: DrivePartition) -> Double? {
        let used = part.volumes.compactMap(\.used).reduce(0, +)
        guard part.size > 0, used > 0 else { return nil }
        return min(1, Double(used) / Double(part.size))
    }
}

/// A partition with no volume we can show (EFI, empty, unknown format).
private struct PartitionRow: View {
    let part: DrivePartition

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "square.split.2x1").foregroundStyle(.secondary).frame(width: 20)
            Text(part.title).font(.callout)
            Text(part.content).font(.caption).foregroundStyle(.secondary)
            Spacer()
            Text(Drives.bytes(part.size)).font(.caption).foregroundStyle(.secondary).monospacedDigit()
        }
    }
}

private struct VolumeRow: View {
    @Environment(AppState.self) private var state
    let volume: DriveVolume
    var container: String?

    private var model: DrivesModel { state.drives }

    var body: some View {
        let busy = model.running != nil
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 10) {
                Image(systemName: volume.isMounted ? "externaldrive.connected.to.line.below" : "externaldrive.badge.xmark")
                    .foregroundStyle(volume.isMounted ? Color.accentColor : .secondary)
                    .frame(width: 20)
                Text(volume.name).font(.callout.weight(.semibold))
                if volume.encrypted {
                    Image(systemName: "lock.fill").font(.caption).foregroundStyle(.secondary).help("Encrypted")
                }
                Text(volume.fileSystem.isEmpty ? "Unknown format" : volume.fileSystem)
                    .font(.caption).foregroundStyle(.secondary)
                if volume.isSystem { Text("macOS").font(.caption).foregroundStyle(.tertiary) }
                Spacer()
                if model.isRunning(on: volume.id) { ProgressView().controlSize(.mini) }
                Text(space).font(.caption).foregroundStyle(.secondary).monospacedDigit()
                menu.disabled(busy)
            }
            if let used = volume.usedFraction, volume.isMounted {
                ProgressView(value: used).tint(used > 0.9 ? .orange : .accentColor).padding(.leading, 30)
            }
            Text(volume.mountPoint ?? "Not mounted").font(.caption2).foregroundStyle(.tertiary).padding(.leading, 30)
        }
    }

    private var space: String {
        if let free = volume.free, volume.isMounted {
            return "\(Drives.bytes(free)) free of \(Drives.bytes(volume.capacity))" + (container != nil ? " (shared)" : "")
        }
        return Drives.bytes(volume.capacity)
    }

    private var menu: some View {
        Menu {
            if volume.isMounted {
                Button("Open in Finder") { model.open(volume) }
            }
            if volume.canRename {
                Button("Rename…") { model.sheet = .rename(volume) }
            }
            if !volume.isStartup && !volume.isSystem {
                Divider()
                if volume.isMounted {
                    Button("Unmount") { model.perform(.unmount(volume.id), target: volume.id) }
                } else {
                    Button("Mount") { model.perform(.mount(volume.id), target: volume.id) }
                }
            }
            Divider()
            Button("First Aid: Check") { model.perform(.verify(volume.id), target: volume.id) }
            if !volume.isStartup {
                Button("First Aid: Repair") { model.perform(.repair(volume.id), target: volume.id) }
            }
        } label: {
            Image(systemName: "ellipsis.circle")
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("Actions for this volume")
    }
}

// MARK: - Sheets

/// The last guard before erasing: type the drive's name.
private struct TypeToConfirm: View {
    let disk: DriveDisk
    @Binding var typed: String

    var matches: Bool { Self.matches(typed, disk) }

    static func matches(_ typed: String, _ disk: DriveDisk) -> Bool {
        typed.trimmingCharacters(in: .whitespaces).caseInsensitiveCompare(disk.name) == .orderedSame
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label {
                Text("Everything on **\(disk.name)** (\(Drives.bytes(disk.size))) will be deleted. This can't be undone.")
            } icon: {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.red)
            }
            .fixedSize(horizontal: false, vertical: true)
            let names = disk.allVolumes.filter { !$0.isSystem }.map(\.name)
            if !names.isEmpty {
                Text("Volumes lost: \(names.joined(separator: ", "))").font(.callout).foregroundStyle(.secondary)
            }
            TextField("Type \(disk.name) to confirm", text: $typed)
                .textFieldStyle(.roundedBorder)
        }
        .padding(12)
        .background(.red.opacity(0.08), in: .rect(cornerRadius: 12))
    }
}

private struct EraseSheet: View {
    @Environment(AppState.self) private var state
    @Environment(\.dismiss) private var dismiss
    let disk: DriveDisk
    @State private var name = "Untitled"
    @State private var format: DriveFormat = .exfat
    @State private var scheme: PartitionScheme = .guid
    @State private var typed = ""

    var body: some View {
        let problem = format.problem(withName: name)
        VStack(alignment: .leading, spacing: 16) {
            SheetHeader(symbol: "eraser.fill", color: .red, title: "Erase \(disk.name)",
                        subtitle: "\(disk.kind) · \(Drives.bytes(disk.size)) · \(disk.id)")
            Form {
                TextField("Name", text: $name)
                Picker("Format", selection: $format) {
                    ForEach(DriveFormat.allCases) { Text($0.title).tag($0) }
                }
                Text(format.hint).font(.caption).foregroundStyle(.secondary)
                Picker("Scheme", selection: $scheme) {
                    ForEach(PartitionScheme.allCases) { Text($0.title).tag($0) }
                }
                .disabled(format.needsGUID)
                Text(scheme.hint).font(.caption).foregroundStyle(.secondary)
                if let problem {
                    Label(problem, systemImage: "exclamationmark.circle").font(.caption).foregroundStyle(.orange)
                }
            }
            .formStyle(.grouped)
            .scrollDisabled(true)
            .onChange(of: format) { _, new in if new.needsGUID { scheme = .guid } }
            TypeToConfirm(disk: disk, typed: $typed)
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Erase", role: .destructive) {
                    state.drives.perform(.erase(disk.id, format: format, name: name, scheme: scheme), disk: disk, target: disk.id)
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .tint(.red)
                .disabled(problem != nil || !TypeToConfirm.matches(typed, disk))
            }
        }
        .padding(22)
        .frame(width: 500)
    }
}

private struct PartitionSheet: View {
    @Environment(AppState.self) private var state
    @Environment(\.dismiss) private var dismiss
    let disk: DriveDisk
    @State private var scheme: PartitionScheme = .guid
    @State private var parts: [PartitionPlan.Part] = []
    @State private var typed = ""

    /// Left for the partition table and the EFI partition.
    private var usable: Int64 { max(0, disk.size - 300_000_000) }

    private var plan: PartitionPlan {
        var all = parts
        if !all.isEmpty { all[all.count - 1].size = max(0, usable - all.dropLast().reduce(0) { $0 + $1.size }) }
        return PartitionPlan(scheme: scheme, parts: all)
    }

    var body: some View {
        let plan = plan
        let problem = plan.problem(diskSize: disk.size)
        VStack(alignment: .leading, spacing: 16) {
            SheetHeader(symbol: "square.split.2x1.fill", color: .red, title: "Partition \(disk.name)",
                        subtitle: "Split the drive into 1 to 4 parts. The last part takes the space that's left.")
            PlanBar(plan: plan, total: usable)
            Form {
                Picker("Scheme", selection: $scheme) {
                    ForEach(PartitionScheme.allCases) { Text($0.title).tag($0) }
                }
                ForEach(parts.indices, id: \.self) { i in
                    Section("Part \(i + 1)") {
                        TextField("Name", text: $parts[i].name)
                        Picker("Format", selection: $parts[i].format) {
                            ForEach(DriveFormat.allCases) { Text($0.title).tag($0) }
                        }
                        if i < parts.count - 1 {
                            LabeledContent("Size") {
                                HStack {
                                    Slider(value: sizeBinding(i), in: 0.1...maxGB(i))
                                    Text(Drives.bytes(parts[i].size)).monospacedDigit().frame(width: 80, alignment: .trailing)
                                }
                            }
                        } else {
                            LabeledContent("Size", value: "\(Drives.bytes(plan.parts[i].size)) (the rest)")
                        }
                    }
                }
            }
            .formStyle(.grouped)
            .frame(height: min(420, CGFloat(80 + parts.count * 150)))
            HStack {
                Button {
                    addPart()
                } label: {
                    Label("Add Part", systemImage: "plus")
                }
                .disabled(parts.count >= 4)
                Button {
                    parts.removeLast()
                } label: {
                    Label("Remove Last", systemImage: "minus")
                }
                .disabled(parts.count <= 1)
                Spacer()
                if let problem {
                    Label(problem, systemImage: "exclamationmark.circle").font(.caption).foregroundStyle(.orange)
                }
            }
            TypeToConfirm(disk: disk, typed: $typed)
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Partition", role: .destructive) {
                    state.drives.perform(.partition(disk.id, plan), disk: disk, target: disk.id)
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .tint(.red)
                .disabled(problem != nil || !TypeToConfirm.matches(typed, disk))
            }
        }
        .padding(22)
        .frame(width: 540)
        .onAppear {
            if parts.isEmpty {
                parts = [.init(name: "Part 1", format: .exfat, size: usable / 2), .init(name: "Part 2", format: .exfat, size: usable / 2)]
            }
        }
    }

    private func maxGB(_ i: Int) -> Double {
        let others = parts.indices.filter { $0 != i && $0 != parts.count - 1 }.reduce(Int64(0)) { $0 + parts[$1].size }
        return max(0.2, Double(usable - others - PartitionPlan.minimumSize) / 1e9)
    }

    private func sizeBinding(_ i: Int) -> Binding<Double> {
        Binding(get: { Double(parts[i].size) / 1e9 },
                set: { parts[i].size = Int64(($0 * 10).rounded() / 10 * 1e9) })
    }

    private func addPart() {
        guard parts.count < 4 else { return }
        // Split the last part's space in two.
        let last = plan.parts.last?.size ?? usable
        parts[parts.count - 1].size = last / 2
        parts.append(.init(name: "Part \(parts.count + 1)", format: .exfat, size: last / 2))
    }
}

private struct PlanBar: View {
    let plan: PartitionPlan
    let total: Int64
    private static let colors: [Color] = [.blue, .mint, .purple, .orange]

    var body: some View {
        GeometryReader { geo in
            HStack(spacing: 2) {
                ForEach(Array(plan.parts.enumerated()), id: \.offset) { i, part in
                    let width = total > 0 ? geo.size.width * Double(part.size) / Double(total) : 0
                    ZStack {
                        Rectangle().fill(Self.colors[i % 4].gradient)
                        Text(part.name).font(.caption.weight(.semibold)).foregroundStyle(.white).lineLimit(1).padding(.horizontal, 4)
                    }
                    .frame(width: max(4, width - 2))
                }
            }
        }
        .frame(height: 26)
        .clipShape(.rect(cornerRadius: 6))
    }
}

private struct RenameSheet: View {
    @Environment(AppState.self) private var state
    @Environment(\.dismiss) private var dismiss
    let volume: DriveVolume
    @State private var name = ""

    var body: some View {
        let format = DriveFormat(fileSystem: volume.fileSystem) ?? .apfs
        let trimmed = format.cleaned(name)
        let problem = trimmed == volume.name ? "Type a new name." : format.problem(withName: name)
        VStack(alignment: .leading, spacing: 16) {
            SheetHeader(symbol: "pencil", color: .mint, title: "Rename \(volume.name)", subtitle: volume.fileSystem)
            TextField("New name", text: $name)
                .textFieldStyle(.roundedBorder)
                .onSubmit { if problem == nil { rename(trimmed) } }
            if let problem, !name.isEmpty {
                Label(problem, systemImage: "exclamationmark.circle").font(.caption).foregroundStyle(.orange)
            }
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Rename") { rename(trimmed) }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
                    .disabled(problem != nil)
            }
        }
        .padding(22)
        .frame(width: 400)
        .onAppear { name = volume.name }
    }

    private func rename(_ newName: String) {
        state.drives.perform(.rename(volume.id, to: newName), target: volume.id)
        dismiss()
    }
}

enum Drives {
    static func bytes(_ value: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: value, countStyle: .file)
    }
}
