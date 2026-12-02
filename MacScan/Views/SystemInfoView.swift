import MacScanCore
import SwiftUI

/// The System section: this Mac, battery, charger, disks, USB, displays, Bluetooth, Wi-Fi and network.
/// It only looks; nothing is changed.
struct SystemInfoView: View {
    @Environment(AppState.self) private var state

    var body: some View {
        let model = state.systemInfo
        VStack(spacing: 0) {
            header(model)
            Divider()
            if let report = model.report, report.problem == nil {
                content(report, model: model)
            } else if let problem = model.report?.problem {
                SectionEmptyState(symbol: "exclamationmark.triangle.fill", color: .orange, title: "Couldn't read system details",
                                  message: problem, buttonTitle: "Try Again", action: { model.refresh() })
            } else {
                SectionEmptyState(symbol: "laptopcomputer", color: .cyan,
                                  title: model.isChecking ? "Reading system details…" : "System",
                                  message: "Your Mac, battery, charger, disks, USB, Wi-Fi and network in one place.",
                                  isBusy: model.isChecking, buttonTitle: "Check System", action: { model.refresh() })
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .navigationTitle("System")
        .task {
            if model.report == nil { model.refresh() }
        }
    }

    // MARK: Header

    private func header(_ model: SystemInfoModel) -> some View {
        let report = model.report.flatMap { $0.problem == nil ? $0 : nil }
        var subtitle = model.isChecking && report == nil ? "Reading…" : "Not checked yet"
        var chips: [CountChip] = []
        if let report {
            subtitle = [report.mac.map { "\($0.name), \($0.chip), \($0.memory)" }, report.mac?.macOS]
                .compactMap { $0 }.joined(separator: " · ")
            let warnings = report.notes.filter { $0.level == .warning }.count
            chips.append(CountChip(symbol: warnings > 0 ? "exclamationmark.triangle.fill" : "checkmark.circle.fill",
                                   text: warnings > 0 ? "\(warnings) to look at" : "All looks fine", color: warnings > 0 ? .orange : .green))
            if let disk = report.disks.first {
                chips.append(CountChip(symbol: "internaldrive.fill", text: "\(Self.bytes(disk.free)) free", color: .blue))
            }
            if let battery = report.battery, let max = battery.maxCapacity {
                chips.append(CountChip(symbol: "battery.100percent", text: "Battery \(max)%", color: battery.needsService || max < 80 ? .orange : .green))
            }
        }
        return SectionHeader(title: "System", subtitle: subtitle, symbol: "laptopcomputer", color: .cyan,
                             chips: chips, isBusy: model.isChecking) {
            Button {
                model.copyReport()
            } label: {
                Label("Copy Report", systemImage: "doc.on.doc")
            }
            .help("Copy a plain-text summary. The serial number is left out.")
            .disabled(report == nil)
            Button {
                model.refresh()
            } label: {
                Label("Check Again", systemImage: "arrow.clockwise")
            }
            .disabled(model.isChecking)
        }
    }

    // MARK: Content

    private func content(_ report: SystemInfoReport, model: SystemInfoModel) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                let notes = report.notes
                if !notes.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(notes) { note in
                            Label(note.text, systemImage: note.level == .warning ? "exclamationmark.triangle.fill" : "info.circle.fill")
                                .font(.callout)
                                .foregroundStyle(note.level == .warning ? Color.orange : Color.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .glassCard(tint: .orange, radius: 16)
                }

                LazyVGrid(columns: [GridItem(.adaptive(minimum: 340), spacing: 16, alignment: .top)], alignment: .leading, spacing: 16) {
                    if let mac = report.mac { macCard(mac, model: model) }
                    if report.battery != nil || report.charger != nil { powerCard(report) }
                    disksCard(report.disks, model: model)
                    wifiCard(report.wifi)
                    networkCard(report.network)
                    portsCard(report, model: model)
                    if let bluetooth = report.bluetooth { bluetoothCard(bluetooth, model: model) }
                    if !report.displays.isEmpty { displaysCard(report.displays) }
                }
            }
            .padding(20)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 0) {
                Divider()
                SectionFootnote(text: "Taken \(report.takenAt.formatted(date: .omitted, time: .standard)). MacScan only reads these details; it never changes anything.")
            }
        }
    }

    private func macCard(_ mac: MacOverview, model: SystemInfoModel) -> some View {
        InfoCard(title: "This Mac", symbol: "laptopcomputer", color: .cyan) {
            InfoRow("Model", "\(mac.name) (\(mac.modelID))")
            InfoRow("Chip", mac.chip)
            if let cores = mac.cores { InfoRow("Cores", cores) }
            InfoRow("Memory", mac.memory)
            InfoRow("macOS", mac.macOS)
            if let booted = mac.bootedAt {
                InfoRow("Running since", "\(booted.formatted(date: .abbreviated, time: .shortened)) (\(booted.formatted(.relative(presentation: .named))))")
            }
            if let serial = mac.serial {
                HStack {
                    Text("Serial number").foregroundStyle(.secondary)
                    Spacer()
                    if model.showSerial {
                        Text(serial).monospaced().textSelection(.enabled)
                        Button("Copy") { model.copy(serial) }.buttonStyle(.link)
                    } else {
                        Button("Show") { model.showSerial = true }
                            .buttonStyle(.link)
                            .help("Hidden so it doesn't end up in screenshots")
                    }
                }
                .font(.callout)
            }
        }
    }

    private func powerCard(_ report: SystemInfoReport) -> some View {
        InfoCard(title: "Battery & Charger", symbol: report.charger?.connected == true ? "battery.100percent.bolt" : "battery.75percent",
                 color: .green, settings: ("Battery Settings", "com.apple.Battery-Settings.extension")) {
            if let battery = report.battery {
                if let percent = battery.percent {
                    InfoRow("Charge", "\(percent)%" + (battery.charging ? ", charging" : battery.fullyCharged ? ", full" : ""))
                }
                if let condition = battery.condition {
                    InfoRow("Condition", condition, color: battery.needsService ? .orange : .green)
                }
                if let max = battery.maxCapacity {
                    InfoRow("Holds", "\(max)% of when new", color: max < 80 ? .orange : nil)
                        .help("How much charge the battery holds now compared to new. Under 80% means noticeably shorter battery life.")
                }
                if let design = battery.designMAh, let full = battery.fullMAh {
                    InfoRow("Capacity", "\(full) of \(design) mAh")
                }
                if let cycles = battery.cycles {
                    InfoRow("Charge cycles", "\(cycles)")
                        .help("One cycle is using 100% of the battery, in one go or over several days. Mac batteries are made for about 1,000.")
                }
            } else {
                InfoRow("Battery", "None (desktop Mac)")
            }
            if let charger = report.charger {
                Divider().padding(.vertical, 2)
                if charger.connected {
                    InfoRow("Charger", charger.name ?? "Connected")
                    if let watts = charger.watts { InfoRow("Charger power", "\(watts) W" + (charger.wireless ? ", wireless" : "")) }
                    if let drawing = charger.drawingWatts {
                        InfoRow("Using now", String(format: "%.0f W", drawing))
                            .help("Power the Mac takes from the charger right now, for running and charging")
                    }
                    if let maker = charger.maker { InfoRow("Made by", maker) }
                } else {
                    InfoRow("Charger", "Not connected")
                }
            }
        }
    }

    private func disksCard(_ disks: [DiskVolume], model: SystemInfoModel) -> some View {
        InfoCard(title: "Storage", symbol: "internaldrive.fill", color: .blue, settings: ("Storage Settings", "com.apple.settings.Storage")) {
            if disks.isEmpty { InfoRow("Disks", "None found") }
            ForEach(Array(disks.enumerated()), id: \.element.id) { index, disk in
                if index > 0 { Divider().padding(.vertical, 2) }
                VStack(alignment: .leading, spacing: 5) {
                    HStack {
                        Image(systemName: disk.isInternal ? "internaldrive" : "externaldrive")
                            .foregroundStyle(.secondary)
                        Text(disk.name).font(.callout.weight(.semibold))
                        Text(disk.isInternal ? "Internal" : (disk.connection ?? "External"))
                            .font(.caption).foregroundStyle(.secondary)
                        Spacer()
                        Text("\(Self.bytes(disk.free)) free of \(Self.bytes(disk.total))")
                            .font(.caption).foregroundStyle(.secondary).monospacedDigit()
                    }
                    let low = disk.total > 0 && Double(disk.free) / Double(disk.total) < 0.1
                    ProgressView(value: disk.usedFraction)
                        .tint(low ? .orange : .blue)
                    HStack(spacing: 10) {
                        if let fs = disk.fileSystem { Text(fs) }
                        if let smart = disk.smart {
                            Label("Health: \(smart)", systemImage: disk.smartFailing ? "exclamationmark.triangle.fill" : "checkmark.seal.fill")
                                .foregroundStyle(disk.smartFailing ? .orange : .green)
                                .help("The drive's own health check (SMART)")
                        }
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
                .contentShape(Rectangle())
                .contextMenu { Button("Show in Finder") { model.reveal(disk) } }
            }
        }
    }

    private func wifiCard(_ wifi: WiFiInfo?) -> some View {
        InfoCard(title: "Wi-Fi", symbol: "wifi", color: .indigo, settings: ("Wi-Fi Settings", "com.apple.wifi-settings-extension")) {
            if let wifi {
                if !wifi.powerOn {
                    InfoRow("Status", "Off")
                } else if !wifi.connected {
                    InfoRow("Status", "On, not connected")
                } else {
                    InfoRow("Network", wifi.networkName ?? "Name hidden by macOS")
                        .help(wifi.networkName == nil ? "macOS only shares the network name with apps that have Location access." : "")
                    InfoRow("Signal", "\(wifi.signal.rawValue) (\(wifi.rssi) dBm)", color: wifi.signal == .weak ? .orange : wifi.signal == .fair ? nil : .green)
                        .help("Noise \(wifi.noise) dBm. Closer to 0 is stronger.")
                    InfoRow("Security", wifi.security.label, color: wifi.security.isWeak ? .orange : .green)
                    if let channel = wifi.channel {
                        InfoRow("Channel", ["\(channel)", wifi.band, wifi.width].compactMap { $0 }.joined(separator: " · "))
                    }
                    if let standard = wifi.standard { InfoRow("Standard", standard) }
                    if wifi.rateMbps > 0 { InfoRow("Link speed", String(format: "%.0f Mb/s", wifi.rateMbps)) }
                }
            } else {
                InfoRow("Wi-Fi", "No Wi-Fi hardware found")
            }
        }
    }

    private func networkCard(_ network: NetworkOverview) -> some View {
        InfoCard(title: "Network", symbol: "network", color: .teal, settings: ("Network Settings", "com.apple.Network-Settings.extension")) {
            if network.interfaces.isEmpty {
                InfoRow("Connection", "Not connected", color: .orange)
            }
            ForEach(network.interfaces) { interface in
                InfoRow(interface.name, interface.ipv4.joined(separator: ", "), copyable: true)
            }
            if let router = network.router { InfoRow("Router", router, copyable: true) }
            if !network.dns.isEmpty {
                InfoRow("DNS", network.dns.joined(separator: ", "), copyable: true)
                    .help("The servers that turn website names into addresses")
            }
            InfoRow("VPN", network.vpnOn ? (network.vpns.isEmpty ? "On" : network.vpns.joined(separator: ", ")) : "Off",
                    color: network.vpnOn ? .green : nil)
                .help("On when a VPN set up in System Settings is connected, or a VPN app has a tunnel open")
        }
    }

    private func portsCard(_ report: SystemInfoReport, model: SystemInfoModel) -> some View {
        InfoCard(title: "USB & Thunderbolt", symbol: "cable.connector", color: .orange) {
            let devices = report.usb
            if devices.isEmpty {
                InfoRow("USB", "Nothing connected")
            }
            ForEach(devices) { device in
                HStack(spacing: 8) {
                    Image(systemName: device.isHub ? "rectangle.connected.to.line.below" : "cable.connector.horizontal")
                        .foregroundStyle(.secondary)
                        .frame(width: 16)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(device.name).font(.callout)
                        if let maker = device.maker { Text(maker).font(.caption).foregroundStyle(.secondary) }
                    }
                    Spacer()
                    if let speed = device.speed { Text(speed).font(.caption).foregroundStyle(.secondary).monospacedDigit() }
                }
                .padding(.leading, CGFloat(device.depth) * 18)
                ForEach(report.drives(on: device)) { drive in
                    DriveSpeedRow(disk: drive, link: LinkSpeed.parse(device.speed), model: model)
                        .padding(.leading, CGFloat(device.depth) * 18 + 24)
                }
            }
            let tb = report.thunderbolt
            if !tb.isEmpty {
                Divider().padding(.vertical, 2)
                let connected = tb.flatMap(\.devices)
                if connected.isEmpty {
                    InfoRow("Thunderbolt", "\(tb.count) port\(tb.count == 1 ? "" : "s"), nothing connected"
                            + (tb.first?.speed.map { " · \($0.lowercased())" } ?? ""))
                } else {
                    ForEach(connected, id: \.self) { InfoRow("Thunderbolt", $0) }
                }
            }
            let others = report.otherExternalDrives
            if !others.isEmpty {
                Divider().padding(.vertical, 2)
                ForEach(others) { drive in
                    DriveSpeedRow(disk: drive, link: nil, model: model)
                }
            }
        }
    }

    private func bluetoothCard(_ bluetooth: BluetoothInfo, model: SystemInfoModel) -> some View {
        @Bindable var model = model
        return InfoCard(title: "Bluetooth", symbol: "dot.radiowaves.left.and.right", color: .blue,
                        settings: ("Bluetooth Settings", "com.apple.BluetoothSettings")) {
            InfoRow("Status", bluetooth.on ? (bluetooth.discoverable ? "On, visible to others" : "On") : "Off")
            if bluetooth.on && bluetooth.connected.isEmpty {
                InfoRow("Connected", "Nothing")
            }
            ForEach(bluetooth.connected) { device in
                deviceRow(device, connected: true)
            }
            if !bluetooth.paired.isEmpty {
                DisclosureGroup("\(bluetooth.paired.count) more paired, not connected", isExpanded: $model.showPaired) {
                    ForEach(bluetooth.paired) { deviceRow($0, connected: false) }
                }
                .font(.callout)
                .foregroundStyle(.secondary)
            }
        }
    }

    private func deviceRow(_ device: BluetoothDevice, connected: Bool) -> some View {
        HStack(spacing: 8) {
            Image(systemName: Self.symbol(forBluetooth: device.kind))
                .foregroundStyle(connected ? Color.blue : Color.secondary)
                .frame(width: 16)
            Text(device.name).font(.callout).foregroundStyle(connected ? .primary : .secondary)
            if let kind = device.kind { Text(kind).font(.caption).foregroundStyle(.secondary) }
            Spacer()
            if let battery = device.battery {
                Label(battery, systemImage: "battery.75percent").font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private func displaysCard(_ displays: [DisplayInfo]) -> some View {
        InfoCard(title: "Displays", symbol: "display.2", color: .purple, settings: ("Displays Settings", "com.apple.Displays-Settings.extension")) {
            ForEach(displays) { display in
                HStack(spacing: 8) {
                    Image(systemName: display.builtIn ? "laptopcomputer" : "display").foregroundStyle(.secondary).frame(width: 16)
                    VStack(alignment: .leading, spacing: 1) {
                        HStack(spacing: 6) {
                            Text(display.name).font(.callout)
                            if display.main { Text("Main").font(.caption2.weight(.semibold)).foregroundStyle(.purple) }
                        }
                        if let pixels = display.pixels { Text("\(pixels) pixels").font(.caption).foregroundStyle(.secondary) }
                    }
                    Spacer()
                    if let resolution = display.resolution {
                        Text(resolution).font(.caption).foregroundStyle(.secondary).monospacedDigit()
                            .help("Looks like this size; refresh rate after @")
                    }
                }
            }
        }
    }

    static func bytes(_ count: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: count, countStyle: .file)
    }

    static func symbol(forBluetooth kind: String?) -> String {
        switch kind?.lowercased() {
        case "headphones", "headset": "headphones"
        case "mouse": "computermouse"
        case "keyboard": "keyboard"
        case "speaker": "hifispeaker"
        case "gamepad": "gamecontroller"
        case "trackpad": "rectangle.and.hand.point.up.left"
        default: "dot.radiowaves.right"
        }
    }
}

/// A drive under its USB device, with a Test Speed button and the result.
private struct DriveSpeedRow: View {
    let disk: DiskVolume
    let link: LinkSpeed?
    let model: SystemInfoModel

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Image(systemName: "externaldrive.fill").foregroundStyle(.orange).frame(width: 16)
                Text(disk.name).font(.callout.weight(.medium))
                if let fs = disk.fileSystem { Text(fs).font(.caption).foregroundStyle(.secondary) }
                Spacer()
                actionButton
            }
            switch model.speedTests[disk.mountPoint] {
            case .running(let phase, let fraction):
                VStack(alignment: .leading, spacing: 3) {
                    ProgressView(value: fraction).tint(.orange)
                    Text(phase == .writing ? "Writing test file…" : "Reading it back…")
                        .font(.caption).foregroundStyle(.secondary)
                }
            case .done(let result):
                resultView(result)
            case .failed(let message):
                Label(message, systemImage: "exclamationmark.triangle.fill")
                    .font(.caption).foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            case nil:
                EmptyView()
            }
        }
        .padding(10)
        .background(Color.orange.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))
    }

    @ViewBuilder
    private var actionButton: some View {
        if model.testingDrive == disk.mountPoint {
            Button("Stop") { model.cancelSpeedTest() }
                .controlSize(.small)
        } else {
            Button {
                model.testSpeed(disk)
            } label: {
                Label(model.speedTests[disk.mountPoint] == nil ? "Test Speed" : "Test Again", systemImage: "speedometer")
            }
            .controlSize(.small)
            .disabled(model.testingDrive != nil || !disk.writable)
            .help(disk.writable
                  ? "Writes a test file of up to 1 GB to this drive, reads it back, then deletes it. Takes about 15 seconds."
                  : "This drive is read-only, so it can't be tested.")
        }
    }

    private func resultView(_ result: DriveSpeedResult) -> some View {
        let top = max(link?.practicalMBps ?? 0, result.writeMBps, result.readMBps, 1)
        let verdict = result.verdict(link: link)
        return VStack(alignment: .leading, spacing: 5) {
            speedBar("Write", result.writeMBps, top: top)
            speedBar("Read", result.readMBps, top: top)
            if let link {
                Text("This connection (\(Self.linkText(link))) can carry about \(Int(link.practicalMBps)) MB/s.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Label(result.advice(link: link), systemImage: verdict == .slowLink ? "exclamationmark.triangle.fill" : verdict == .linkLimit ? "checkmark.circle.fill" : "info.circle")
                .font(.caption)
                .foregroundStyle(verdict == .slowLink ? Color.orange : verdict == .linkLimit ? Color.green : Color.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func speedBar(_ label: String, _ value: Double, top: Double) -> some View {
        HStack(spacing: 8) {
            Text(label).font(.caption).foregroundStyle(.secondary).frame(width: 36, alignment: .leading)
            GeometryReader { geo in
                Capsule().fill(.quaternary)
                    .overlay(alignment: .leading) {
                        Capsule().fill(Color.orange.gradient).frame(width: max(4, geo.size.width * min(1, value / top)))
                    }
            }
            .frame(height: 6)
            Text(Self.speed(value)).font(.caption.weight(.semibold)).monospacedDigit().frame(width: 74, alignment: .trailing)
        }
    }

    static func speed(_ mbps: Double) -> String {
        mbps >= 1000 ? String(format: "%.1f GB/s", mbps / 1000) : String(format: "%.0f MB/s", mbps)
    }

    static func linkText(_ link: LinkSpeed) -> String {
        link.megabits >= 1000 ? String(format: "%g Gb/s", link.megabits / 1000) : String(format: "%g Mb/s", link.megabits)
    }
}

/// A glass card with a colored icon, a title and rows.
private struct InfoCard<Content: View>: View {
    @Environment(AppState.self) private var state
    let title: String
    let symbol: String
    let color: Color
    var settings: (title: String, pane: String)?
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                IconTile(symbol: symbol, color: color, size: 26)
                Text(title).font(.headline)
                Spacer()
                if let settings {
                    Button {
                        state.systemInfo.openSettings(settings.pane)
                    } label: {
                        Image(systemName: "arrow.up.forward.app")
                    }
                    .buttonStyle(.borderless)
                    .help("Open \(settings.title)")
                }
            }
            VStack(alignment: .leading, spacing: 7) { content }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .glassCard(radius: 16)
    }
}

/// "Label ........ value", with an optional color for the value and a Copy menu.
private struct InfoRow: View {
    @Environment(AppState.self) private var state
    let label: String
    let value: String
    var color: Color?
    var copyable = false

    init(_ label: String, _ value: String, color: Color? = nil, copyable: Bool = false) {
        self.label = label
        self.value = value
        self.color = color
        self.copyable = copyable
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(label).foregroundStyle(.secondary)
            Spacer(minLength: 12)
            Text(value)
                .multilineTextAlignment(.trailing)
                .foregroundStyle(color.map { AnyShapeStyle($0) } ?? AnyShapeStyle(.primary))
                .textSelection(.enabled)
        }
        .font(.callout)
        .contextMenu {
            if copyable { Button("Copy") { state.systemInfo.copy(value) } }
        }
    }
}
