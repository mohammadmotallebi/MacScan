import CoreWLAN
import Darwin
import Foundation
import IOKit

// A read-only look at this Mac's hardware and connections: the Mac itself, battery, charger,
// disks, USB and Thunderbolt, displays, Bluetooth, Wi-Fi and network. Nothing is changed.

public struct MacOverview: Sendable, Equatable {
    public var name: String
    public var modelID: String
    public var chip: String
    public var memory: String
    public var cores: String?
    public var macOS: String
    public var serial: String?
    public var bootedAt: Date?
}

public struct BatteryHealth: Sendable, Equatable {
    public var percent: Int?
    public var cycles: Int?
    /// macOS's word for it: "Good", "Service Recommended", …
    public var condition: String?
    /// How much charge it holds compared to new, as a percent.
    public var maxCapacity: Int?
    public var charging: Bool
    public var fullyCharged: Bool
    public var designMAh: Int?
    public var fullMAh: Int?

    /// Anything other than Good/Normal means macOS wants it looked at.
    public var needsService: Bool {
        guard let condition = condition?.lowercased() else { return false }
        return !["good", "normal"].contains(condition)
    }
}

public struct ChargerInfo: Sendable, Equatable {
    public var connected: Bool
    public var name: String?
    public var watts: Int?
    public var maker: String?
    public var wireless: Bool
    /// What the Mac is taking from the charger right now.
    public var drawingWatts: Double?
}

public struct DiskVolume: Sendable, Equatable, Identifiable {
    public var id: String { mountPoint }
    public var name: String
    public var mountPoint: String
    public var total: Int64
    public var free: Int64
    public var isInternal: Bool
    /// "USB", "Thunderbolt", "Apple Fabric", …
    public var connection: String?
    public var drive: String?
    public var fileSystem: String?
    /// "Verified" is healthy. nil when the drive doesn't report it (most USB drives).
    public var smart: String?
    public var writable: Bool
    /// The whole disk, e.g. "disk4" for "disk4s2".
    public var wholeDisk: String?
    /// Location ID of the USB device this drive sits on, matching `USBDevice.id`.
    public var usbLocation: String?

    public var usedFraction: Double { total > 0 ? Double(total - free) / Double(total) : 0 }
    public var smartFailing: Bool { smart.map { !["verified", "not supported"].contains($0.lowercased()) } ?? false }
}

public struct USBDevice: Sendable, Equatable, Identifiable {
    public var id: String
    public var name: String
    public var maker: String?
    public var speed: String?
    /// 0 = plugged into the Mac, 1 = into a hub, …
    public var depth: Int
    public var isHub: Bool { name.localizedCaseInsensitiveContains("hub") }
}

public struct ThunderboltPort: Sendable, Equatable, Identifiable {
    public var id: String
    public var speed: String?
    public var devices: [String]
}

public struct DisplayInfo: Sendable, Equatable, Identifiable {
    public var id: String { "\(name)-\(resolution ?? "")" }
    public var name: String
    public var resolution: String?
    public var pixels: String?
    public var builtIn: Bool
    public var main: Bool
}

public struct BluetoothDevice: Sendable, Equatable, Identifiable {
    public var id: String { address ?? name }
    public var name: String
    public var kind: String?
    public var address: String?
    /// "100%", or "L 80% · R 90% · Case 50%" for earbuds.
    public var battery: String?
}

public struct BluetoothInfo: Sendable, Equatable {
    public var on: Bool
    public var discoverable: Bool
    public var connected: [BluetoothDevice]
    public var paired: [BluetoothDevice]
}

public enum WiFiSecurity: Sendable, Equatable {
    case none, wep, wpa, wpa2, wpa3, enterprise, owe, unknown

    /// CoreWLAN's CWSecurity raw values.
    public static func from(raw: Int) -> WiFiSecurity {
        switch raw {
        case 0: .none
        case 1, 6: .wep
        case 2, 3: .wpa
        case 4, 5: .wpa2
        case 11, 13: .wpa3
        case 7, 8, 9, 10, 12: .enterprise
        case 14, 15: .owe
        default: .unknown
        }
    }

    public var label: String {
        switch self {
        case .none: "None (open)"
        case .wep: "WEP"
        case .wpa: "WPA"
        case .wpa2: "WPA2"
        case .wpa3: "WPA3"
        case .enterprise: "Enterprise"
        case .owe: "Enhanced Open"
        case .unknown: "Unknown"
        }
    }

    /// Others nearby can read or break into this kind of network.
    public var isWeak: Bool { [.none, .wep, .wpa].contains(self) }
}

public struct WiFiInfo: Sendable, Equatable {
    public var interface: String
    public var powerOn: Bool
    /// nil when macOS hides it (MacScan has no Location access) or when not connected.
    public var networkName: String?
    public var connected: Bool
    public var rssi: Int
    public var noise: Int
    public var channel: Int?
    public var band: String?
    public var width: String?
    public var security: WiFiSecurity
    public var standard: String?
    public var rateMbps: Double
    public var country: String?

    public init(interface: String, powerOn: Bool, networkName: String?, connected: Bool, rssi: Int, noise: Int, channel: Int?,
                band: String?, width: String?, security: WiFiSecurity, standard: String?, rateMbps: Double, country: String?) {
        self.interface = interface
        self.powerOn = powerOn
        self.networkName = networkName
        self.connected = connected
        self.rssi = rssi
        self.noise = noise
        self.channel = channel
        self.band = band
        self.width = width
        self.security = security
        self.standard = standard
        self.rateMbps = rateMbps
        self.country = country
    }

    public enum Signal: String, Sendable { case excellent = "Excellent", good = "Good", fair = "Fair", weak = "Weak" }

    public var signal: Signal {
        switch rssi {
        case (-55)...: .excellent
        case (-67)...: .good
        case (-75)...: .fair
        default: .weak
        }
    }
}

public struct InterfaceAddress: Sendable, Equatable {
    public var interface: String
    public var address: String
    public var isIPv6: Bool

    public init(interface: String, address: String, isIPv6: Bool) {
        self.interface = interface
        self.address = address
        self.isIPv6 = isIPv6
    }
}

public struct ActiveInterface: Sendable, Equatable, Identifiable {
    public var id: String { bsdName }
    public var bsdName: String
    /// "Wi-Fi", "Ethernet Adapter (en4)", …
    public var name: String
    public var ipv4: [String]
}

public struct NetworkOverview: Sendable, Equatable {
    public var interfaces: [ActiveInterface]
    public var router: String?
    public var routerInterface: String?
    public var dns: [String]
    /// Names of connected VPNs set up in System Settings.
    public var vpns: [String]
    /// A tunnel (utun/ipsec/ppp) has an IPv4 address: most VPN apps look like this.
    public var tunnel: Bool

    public var vpnOn: Bool { !vpns.isEmpty || tunnel }
}

public struct SystemNote: Sendable, Equatable, Identifiable {
    public enum Level: Sendable { case warning, info }
    public var id: String { text }
    public var level: Level
    public var text: String
}

public struct SystemInfoReport: Sendable {
    public var mac: MacOverview?
    public var battery: BatteryHealth?
    public var charger: ChargerInfo?
    public var disks: [DiskVolume]
    public var usb: [USBDevice]
    public var thunderbolt: [ThunderboltPort]
    public var displays: [DisplayInfo]
    public var bluetooth: BluetoothInfo?
    public var wifi: WiFiInfo?
    public var network: NetworkOverview
    public var takenAt: Date
    public var problem: String?

    /// Things worth knowing, worst first.
    public var notes: [SystemNote] {
        var notes: [SystemNote] = []
        if let battery {
            if battery.needsService {
                notes.append(.init(level: .warning, text: "Battery: macOS says “\(battery.condition ?? "")”. Have it checked."))
            } else if let max = battery.maxCapacity, max < 80 {
                notes.append(.init(level: .warning, text: "Battery holds \(max)% of its first charge. Expect shorter battery life."))
            }
        }
        for disk in disks {
            if disk.smartFailing {
                notes.append(.init(level: .warning, text: "\(disk.name): the drive reports a health problem (\(disk.smart ?? "")). Back it up now."))
            }
            if disk.writable, disk.total > 0, Double(disk.free) / Double(disk.total) < 0.1 {
                notes.append(.init(level: .warning, text: "\(disk.name) is almost full (\(Self.bytes(disk.free)) free). macOS slows down when space runs low."))
            }
        }
        if let wifi, wifi.connected {
            if wifi.security.isWeak {
                notes.append(.init(level: .warning, text: "Wi-Fi uses \(wifi.security.label) security. Others nearby may see your traffic; use a VPN or another network."))
            }
            if wifi.signal == .weak {
                notes.append(.init(level: .info, text: "Wi-Fi signal is weak (\(wifi.rssi) dBm). Moving closer to the router helps."))
            }
        }
        for device in usb where !drives(on: device).isEmpty {
            if LinkSpeed.parse(device.speed)?.isUSB2OrSlower == true {
                notes.append(.init(level: .warning, text: "\(device.name) runs at USB 2 speed (about 40 MB/s). Try a USB 3 cable or port."))
            }
        }
        if bluetooth?.discoverable == true {
            notes.append(.init(level: .info, text: "Bluetooth is visible to nearby devices."))
        }
        return notes
    }

    /// Drives that sit on this USB device.
    public func drives(on device: USBDevice) -> [DiskVolume] {
        disks.filter { $0.usbLocation == device.id }
    }

    /// External drives not matched to a USB row (Thunderbolt, or USB that couldn't be traced).
    public var otherExternalDrives: [DiskVolume] {
        let ids = Set(usb.map(\.id))
        return disks.filter { !$0.isInternal && !($0.usbLocation.map(ids.contains) ?? false) }
    }

    static func bytes(_ count: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: count, countStyle: .file)
    }

    /// Plain text for Copy Report. The serial number is left out.
    public var text: String {
        var lines: [String] = ["MacScan system report, \(takenAt.formatted(date: .abbreviated, time: .shortened))", ""]
        if let mac {
            lines.append("This Mac: \(mac.name) (\(mac.modelID)), \(mac.chip), \(mac.memory) memory")
            if let cores = mac.cores { lines.append("  \(cores)") }
            lines.append("  \(mac.macOS)")
            if let booted = mac.bootedAt { lines.append("  Started \(booted.formatted(date: .abbreviated, time: .shortened))") }
        }
        if let battery {
            var line = "Battery: \(battery.percent.map { "\($0)%" } ?? "?")"
            if let condition = battery.condition { line += ", \(condition)" }
            if let max = battery.maxCapacity { line += ", holds \(max)% of new" }
            if let cycles = battery.cycles { line += ", \(cycles) cycles" }
            lines.append(line)
        }
        if let charger {
            if charger.connected {
                var line = "Charger: \(charger.name ?? "connected")"
                if let watts = charger.watts { line += ", \(watts) W" }
                if let drawing = charger.drawingWatts { line += String(format: ", using %.0f W now", drawing) }
                lines.append(line)
            } else {
                lines.append("Charger: not connected")
            }
        }
        for disk in disks {
            lines.append("Disk: \(disk.name) \(Self.bytes(disk.total)), \(Self.bytes(disk.free)) free, \(disk.isInternal ? "internal" : disk.connection ?? "external")\(disk.smart.map { ", SMART \($0)" } ?? "")")
        }
        for device in usb {
            lines.append("USB: \(String(repeating: "  ", count: device.depth))\(device.name)\(device.maker.map { " (\($0))" } ?? "")\(device.speed.map { ", \($0)" } ?? "")")
        }
        for port in thunderbolt where !port.devices.isEmpty {
            lines.append("Thunderbolt: \(port.devices.joined(separator: ", "))")
        }
        for display in displays {
            lines.append("Display: \(display.name)\(display.resolution.map { ", \($0)" } ?? "")")
        }
        if let bluetooth {
            lines.append("Bluetooth: \(bluetooth.on ? "on" : "off"), \(bluetooth.connected.count) connected, \(bluetooth.paired.count) more paired")
            for device in bluetooth.connected {
                lines.append("  \(device.name)\(device.kind.map { " (\($0))" } ?? "")\(device.battery.map { ", battery \($0)" } ?? "")")
            }
        }
        if let wifi {
            if wifi.connected {
                var line = "Wi-Fi: \(wifi.networkName ?? "connected"), \(wifi.signal.rawValue.lowercased()) signal (\(wifi.rssi) dBm)"
                if let channel = wifi.channel { line += ", channel \(channel)" }
                if let band = wifi.band { line += " \(band)" }
                line += ", \(wifi.security.label)"
                lines.append(line)
            } else {
                lines.append("Wi-Fi: \(wifi.powerOn ? "on, not connected" : "off")")
            }
        }
        for interface in network.interfaces {
            lines.append("Network: \(interface.name) \(interface.ipv4.joined(separator: ", "))")
        }
        if let router = network.router { lines.append("Router: \(router)") }
        if !network.dns.isEmpty { lines.append("DNS: \(network.dns.joined(separator: ", "))") }
        lines.append("VPN: \(network.vpnOn ? (network.vpns.isEmpty ? "on" : network.vpns.joined(separator: ", ")) : "off")")
        let notes = notes
        if !notes.isEmpty {
            lines.append("")
            lines.append(contentsOf: notes.map { "! \($0.text)" })
        }
        return lines.joined(separator: "\n")
    }
}

/// Reads this Mac's hardware and connection details. Read-only; needs no administrator rights.
public struct SystemInfoScanner: Sendable {
    public typealias Runner = @Sendable (String, [String]) async -> PostureCommandOutput?

    var run: Runner
    var wifi: @Sendable () -> WiFiInfo?
    var addresses: @Sendable () -> [InterfaceAddress]
    var usbLocation: @Sendable (String) -> String?
    var now: @Sendable () -> Date

    public init(run: @escaping Runner = SecurityPosture.systemRunner,
                wifi: @escaping @Sendable () -> WiFiInfo? = SystemInfoScanner.systemWiFi,
                addresses: @escaping @Sendable () -> [InterfaceAddress] = SystemInfoScanner.systemAddresses,
                usbLocation: @escaping @Sendable (String) -> String? = SystemInfoScanner.systemUSBLocation,
                now: @escaping @Sendable () -> Date = { Date() }) {
        self.run = run
        self.wifi = wifi
        self.addresses = addresses
        self.usbLocation = usbLocation
        self.now = now
    }

    /// The Wi-Fi type is left out: it scans for nearby networks and takes over 10 seconds.
    static let profilerTypes = ["SPHardwareDataType", "SPSoftwareDataType", "SPPowerDataType", "SPUSBHostDataType", "SPUSBDataType",
                                "SPThunderboltDataType", "SPDisplaysDataType", "SPBluetoothDataType", "SPStorageDataType", "SPNetworkDataType"]

    public func scan() async -> SystemInfoReport {
        async let profiler = run("/usr/sbin/system_profiler", ["-json"] + Self.profilerTypes)
        async let ioreg = run("/usr/sbin/ioreg", ["-rn", "AppleSmartBattery", "-a"])
        async let route = run("/sbin/route", ["-n", "get", "default"])
        async let dns = run("/usr/sbin/scutil", ["--dns"])
        async let vpn = run("/usr/sbin/scutil", ["--nc", "list"])
        let wifi = wifi()
        let addresses = addresses()
        let now = now()

        let json = await profiler.flatMap { Self.json($0.text) } ?? [:]
        let smartBattery = await ioreg.flatMap { Self.ioregBattery($0.text) }
        let gateway = await route.map { Self.parse(route: $0.text) }
        let servers = await dns.map { Self.parse(dns: $0.text) } ?? []
        let vpns = await vpn.map { Self.parse(vpnList: $0.text) } ?? []

        let network = Self.network(addresses: addresses, services: json["SPNetworkDataType"], router: gateway?.router,
                                   routerInterface: gateway?.interface, dns: servers, vpns: vpns)
        return SystemInfoReport(
            mac: Self.mac(hardware: json["SPHardwareDataType"], software: json["SPSoftwareDataType"], now: now),
            battery: Self.battery(power: json["SPPowerDataType"], ioreg: smartBattery),
            charger: Self.charger(power: json["SPPowerDataType"], ioreg: smartBattery),
            disks: Self.disks(json["SPStorageDataType"]).map { disk in
                var disk = disk
                if disk.connection == "USB", let whole = disk.wholeDisk { disk.usbLocation = usbLocation(whole) }
                return disk
            },
            usb: Self.usb(json["SPUSBHostDataType"]) + Self.usb(json["SPUSBDataType"]),
            thunderbolt: Self.thunderbolt(json["SPThunderboltDataType"]),
            displays: Self.displays(json["SPDisplaysDataType"]),
            bluetooth: Self.bluetooth(json["SPBluetoothDataType"]),
            wifi: wifi,
            network: network,
            takenAt: now,
            problem: json.isEmpty ? "MacScan couldn't read system details from system_profiler." : nil)
    }

    // MARK: Parsing

    typealias Dict = [String: Any]

    static func json(_ text: String) -> [String: [Dict]]? {
        guard let start = text.firstIndex(of: "{"),
              let object = try? JSONSerialization.jsonObject(with: Data(text[start...].utf8)) as? Dict else { return nil }
        return object.compactMapValues { $0 as? [Dict] }
    }

    static func string(_ value: Any?) -> String? {
        switch value {
        case let text as String: text.isEmpty ? nil : text
        case let number as NSNumber: number.stringValue
        default: nil
        }
    }

    static func int(_ value: Any?) -> Int? {
        switch value {
        case let number as NSNumber: number.intValue
        case let text as String: Int(text.trimmingCharacters(in: CharacterSet(charactersIn: "% W")))
        default: nil
        }
    }

    static func yes(_ value: Any?) -> Bool {
        if let number = value as? NSNumber { return number.boolValue }
        guard let text = (value as? String)?.lowercased() else { return false }
        return ["true", "yes", "attrib_on", "spdisplays_yes"].contains(text)
    }

    /// "spdisplays_internal" → "internal"; leaves normal text alone.
    static func clean(_ text: String?) -> String? {
        guard let text else { return nil }
        guard let range = text.range(of: "_", options: .backwards), text.hasPrefix("sp") || text.hasPrefix("attrib") else { return text }
        return String(text[range.upperBound...])
    }

    static func mac(hardware: [Dict]?, software: [Dict]?, now: Date) -> MacOverview? {
        guard let hw = hardware?.first else { return nil }
        let sw = software?.first ?? [:]
        let uptime = string(sw["uptime"]).flatMap(parse(uptime:))
        return MacOverview(
            name: string(hw["machine_name"]) ?? "Mac",
            modelID: string(hw["machine_model"]) ?? "",
            chip: string(hw["chip_type"]) ?? string(hw["cpu_type"]) ?? "Unknown chip",
            memory: string(hw["physical_memory"]) ?? "?",
            cores: string(hw["number_processors"]).flatMap(parse(cores:)),
            macOS: string(sw["os_version"]) ?? ProcessInfo.processInfo.operatingSystemVersionString,
            serial: string(hw["serial_number"]),
            bootedAt: uptime.map { now.addingTimeInterval(-$0) })
    }

    /// "proc 16:0:12:4" → "16 cores (12 performance, 4 efficiency)".
    static func parse(cores text: String) -> String? {
        let parts = text.replacingOccurrences(of: "proc ", with: "").split(separator: ":").compactMap { Int($0) }
        guard let total = parts.first, total > 0 else { return nil }
        if parts.count >= 4, parts[2] + parts[3] == total {
            return "\(total) cores (\(parts[2]) performance, \(parts[3]) efficiency)"
        }
        return "\(total) cores"
    }

    /// "up 4:1:53:13" (days:hours:minutes:seconds) → seconds.
    static func parse(uptime text: String) -> TimeInterval? {
        let parts = text.replacingOccurrences(of: "up ", with: "").split(separator: ":").compactMap { Double($0) }
        guard parts.count == 4 else { return nil }
        return parts[0] * 86_400 + parts[1] * 3_600 + parts[2] * 60 + parts[3]
    }

    static func section(_ items: [Dict]?, _ name: String) -> Dict? {
        items?.first { ($0["_name"] as? String) == name }
    }

    static func battery(power: [Dict]?, ioreg: Dict?) -> BatteryHealth? {
        guard let info = section(power, "spbattery_information") else { return nil }
        let charge = info["sppower_battery_charge_info"] as? Dict ?? [:]
        let health = info["sppower_battery_health_info"] as? Dict ?? [:]
        let raw = ioreg?["BatteryData"] as? Dict
        return BatteryHealth(
            percent: int(charge["sppower_battery_state_of_charge"]),
            cycles: int(health["sppower_battery_cycle_count"]),
            condition: string(health["sppower_battery_health"]),
            maxCapacity: int(health["sppower_battery_health_maximum_capacity"]),
            charging: yes(charge["sppower_battery_is_charging"]),
            fullyCharged: yes(charge["sppower_battery_fully_charged"]),
            designMAh: int(ioreg?["DesignCapacity"]) ?? int(raw?["DesignCapacity"]),
            fullMAh: int(ioreg?["AppleRawMaxCapacity"]) ?? int(raw?["AppleRawMaxCapacity"]))
    }

    static func charger(power: [Dict]?, ioreg: Dict?) -> ChargerInfo? {
        let info = section(power, "sppower_ac_charger_information")
        let adapter = ioreg?["AdapterDetails"] as? Dict
        let telemetry = ioreg?["PowerTelemetryData"] as? Dict
        guard info != nil || ioreg != nil else { return nil }
        let connected = info.map { yes($0["sppower_battery_charger_connected"]) } ?? false
            || yes(ioreg?["ExternalConnected"])
        guard connected else { return ChargerInfo(connected: false, wireless: false) }
        var watts = int(info?["sppower_ac_charger_watts"]) ?? int(adapter?["Watts"])
        if watts == nil, let volts = int(adapter?["AdapterVoltage"]), let amps = int(adapter?["Current"]), volts > 0, amps > 0 {
            watts = Int((Double(volts) * Double(amps) / 1_000_000).rounded())
        }
        let drawing = int(telemetry?["SystemPowerIn"]).flatMap { $0 > 0 ? Double($0) / 1000 : nil }
        return ChargerInfo(connected: true,
                           name: string(info?["sppower_ac_charger_name"]) ?? string(adapter?["Name"]),
                           watts: watts,
                           maker: string(info?["sppower_ac_charger_manufacturer"]) ?? string(adapter?["Manufacturer"]),
                           wireless: yes(adapter?["IsWireless"]),
                           drawingWatts: drawing)
    }

    static func ioregBattery(_ text: String) -> Dict? {
        guard let data = text.data(using: .utf8),
              let list = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [Dict] else { return nil }
        return list.first
    }

    static func disks(_ items: [Dict]?) -> [DiskVolume] {
        var volumes: [DiskVolume] = (items ?? []).compactMap { item in
            let drive = item["physical_drive"] as? Dict ?? [:]
            let connection = string(drive["protocol"])
            guard connection != "Disk Image", let mount = string(item["mount_point"]),
                  let total = (item["size_in_bytes"] as? NSNumber)?.int64Value, total > 0 else { return nil }
            return DiskVolume(name: string(item["_name"]) ?? mount, mountPoint: mount, total: total,
                              free: (item["free_space_in_bytes"] as? NSNumber)?.int64Value ?? 0,
                              isInternal: yes(drive["is_internal_disk"]), connection: connection,
                              drive: string(drive["device_name"]), fileSystem: string(item["file_system"]),
                              smart: string(drive["smart_status"]), writable: yes(item["writable"]),
                              wholeDisk: string(item["bsd_name"]).map(Self.wholeDisk))
        }
        // The Data volume is the same space as the startup disk; show it once.
        if volumes.contains(where: { $0.mountPoint == "/" }) {
            volumes.removeAll { $0.mountPoint == "/System/Volumes/Data" }
        }
        return volumes.sorted { a, b in
            if (a.mountPoint == "/") != (b.mountPoint == "/") { return a.mountPoint == "/" }
            if a.isInternal != b.isInternal { return a.isInternal }
            return a.name.localizedStandardCompare(b.name) == .orderedAscending
        }
    }

    static func usb(_ items: [Dict]?) -> [USBDevice] {
        var devices: [USBDevice] = []
        func walk(_ items: [Dict], depth: Int) {
            for item in items {
                let isBus = item["Driver"] != nil || item["host_controller"] != nil
                    || (item["USBDeviceKeyVendorID"] == nil && item["vendor_id"] == nil && string(item["_name"])?.hasSuffix("Bus") == true)
                if !isBus, let name = string(item["_name"]) {
                    let location = string(item["USBKeyLocationID"]) ?? string(item["location_id"]) ?? "\(name)-\(devices.count)"
                    devices.append(USBDevice(
                        id: location, name: name,
                        maker: string(item["USBDeviceKeyVendorName"]) ?? string(item["manufacturer"]),
                        speed: string(item["USBDeviceKeyLinkSpeed"]) ?? string(item["device_speed"]).flatMap(clean),
                        depth: depth))
                }
                if let children = item["_items"] as? [Dict] {
                    walk(children, depth: isBus ? depth : depth + 1)
                }
            }
        }
        walk(items ?? [], depth: 0)
        return devices
    }

    static func thunderbolt(_ items: [Dict]?) -> [ThunderboltPort] {
        (items ?? []).compactMap { bus in
            guard let id = string(bus["_name"]) else { return nil }
            let port = bus["receptacle_1_tag"] as? Dict
            var names: [String] = []
            func walk(_ items: [Dict]) {
                for item in items {
                    if let name = string(item["device_name_key"]) ?? string(item["_name"]) {
                        names.append([string(item["vendor_name_key"]), name].compactMap { $0 }.joined(separator: " "))
                    }
                    if let children = item["_items"] as? [Dict] { walk(children) }
                }
            }
            walk(bus["_items"] as? [Dict] ?? [])
            return ThunderboltPort(id: id, speed: string(port?["current_speed_key"]), devices: names)
        }
    }

    static func displays(_ items: [Dict]?) -> [DisplayInfo] {
        (items ?? []).flatMap { gpu in
            (gpu["spdisplays_ndrvs"] as? [Dict] ?? []).map { screen in
                DisplayInfo(name: string(screen["_name"]) ?? "Display",
                            resolution: string(screen["_spdisplays_resolution"]) ?? string(screen["spdisplays_resolution"]),
                            pixels: string(screen["_spdisplays_pixels"]),
                            builtIn: string(screen["spdisplays_connection_type"]) == "spdisplays_internal",
                            main: yes(screen["spdisplays_main"]))
            }
        }
    }

    static func bluetooth(_ items: [Dict]?) -> BluetoothInfo? {
        guard let info = items?.first else { return nil }
        let controller = info["controller_properties"] as? Dict ?? [:]
        func devices(_ key: String) -> [BluetoothDevice] {
            (info[key] as? [Dict] ?? []).flatMap { entry in
                entry.compactMap { name, value -> BluetoothDevice? in
                    guard let details = value as? Dict else { return nil }
                    let main = string(details["device_batteryLevelMain"])
                    let parts = [("L", "device_batteryLevelLeft"), ("R", "device_batteryLevelRight"), ("Case", "device_batteryLevelCase")]
                        .compactMap { label, key in string(details[key]).map { "\(label) \($0)" } }
                    return BluetoothDevice(name: name, kind: string(details["device_minorType"]),
                                           address: string(details["device_address"]),
                                           battery: main ?? (parts.isEmpty ? nil : parts.joined(separator: " · ")))
                }
            }
        }
        return BluetoothInfo(on: string(controller["controller_state"]).map { $0 == "attrib_on" } ?? true,
                             discoverable: string(controller["controller_discoverable"]) == "attrib_on",
                             connected: devices("device_connected"),
                             paired: devices("device_not_connected"))
    }

    static func parse(route text: String) -> (router: String?, interface: String?) {
        func value(_ key: String) -> String? {
            text.split(separator: "\n").first { $0.trimmingCharacters(in: .whitespaces).hasPrefix(key + ":") }
                .map { $0.split(separator: ":", maxSplits: 1)[1].trimmingCharacters(in: .whitespaces) }
        }
        return (value("gateway"), value("interface"))
    }

    static func parse(dns text: String) -> [String] {
        var servers: [String] = []
        for line in text.split(separator: "\n") where line.contains("nameserver[") {
            guard let value = line.split(separator: ":", maxSplits: 1).last?.trimmingCharacters(in: .whitespaces),
                  !servers.contains(value) else { continue }
            servers.append(value)
        }
        return servers
    }

    /// Lines of `scutil --nc list` that say (Connected) → the quoted VPN name.
    static func parse(vpnList text: String) -> [String] {
        text.split(separator: "\n").compactMap { line in
            guard line.contains("(Connected)") else { return nil }
            let parts = line.split(separator: "\"")
            return parts.count >= 2 ? String(parts[1]) : "VPN"
        }
    }

    static func network(addresses: [InterfaceAddress], services: [Dict]?, router: String?, routerInterface: String?,
                        dns: [String], vpns: [String]) -> NetworkOverview {
        var names: [String: String] = [:]
        for service in services ?? [] {
            if let bsd = string(service["interface"]), let name = string(service["_name"]) { names[bsd] = name }
        }
        let tunnels = ["utun", "ipsec", "ppp", "tun", "tap"]
        let isTunnel = { (name: String) in tunnels.contains { name.hasPrefix($0) } }
        var order: [String] = []
        var ipv4: [String: [String]] = [:]
        for address in addresses where !address.isIPv6 && address.interface != "lo0" && !address.address.hasPrefix("169.254.") {
            if ipv4[address.interface] == nil { order.append(address.interface) }
            ipv4[address.interface, default: []].append(address.address)
        }
        let interfaces = order.map { bsd in
            ActiveInterface(bsdName: bsd, name: names[bsd] ?? (isTunnel(bsd) ? "VPN tunnel (\(bsd))" : bsd), ipv4: ipv4[bsd] ?? [])
        }
        .sorted { a, b in (a.bsdName == routerInterface ? 0 : 1, a.bsdName) < (b.bsdName == routerInterface ? 0 : 1, b.bsdName) }
        return NetworkOverview(interfaces: interfaces, router: router, routerInterface: routerInterface, dns: dns, vpns: vpns,
                               tunnel: interfaces.contains { isTunnel($0.bsdName) } || routerInterface.map(isTunnel) == true)
    }

    // MARK: Live sources

    public static let systemWiFi: @Sendable () -> WiFiInfo? = {
        guard let interface = CWWiFiClient.shared().interface(), let name = interface.interfaceName else { return nil }
        let channel = interface.wlanChannel()
        let band: String? = switch channel?.channelBand.rawValue {
        case 1: "2.4 GHz"
        case 2: "5 GHz"
        case 3: "6 GHz"
        default: nil
        }
        let width: String? = switch channel?.channelWidth.rawValue {
        case 1: "20 MHz"
        case 2: "40 MHz"
        case 3: "80 MHz"
        case 4: "160 MHz"
        default: nil
        }
        let standard: String? = switch interface.activePHYMode().rawValue {
        case 1: "802.11a"
        case 2: "802.11b"
        case 3: "802.11g"
        case 4: "Wi-Fi 4 (802.11n)"
        case 5: "Wi-Fi 5 (802.11ac)"
        case 6: "Wi-Fi 6 (802.11ax)"
        case 7: "Wi-Fi 7 (802.11be)"
        default: nil
        }
        let rssi = interface.rssiValue()
        return WiFiInfo(interface: name, powerOn: interface.powerOn(), networkName: interface.ssid(),
                        connected: channel != nil && rssi != 0,
                        rssi: rssi, noise: interface.noiseMeasurement(), channel: channel?.channelNumber,
                        band: band, width: width, security: .from(raw: interface.security().rawValue),
                        standard: standard, rateMbps: interface.transmitRate(), country: interface.countryCode())
    }

    /// "disk4s2" → "disk4".
    static func wholeDisk(_ bsd: String) -> String {
        guard let match = bsd.firstMatch(of: #/^disk[0-9]+/#) else { return bsd }
        return String(match.0)
    }

    /// Walks up from a disk in the IO registry to the USB device it sits on and returns its location ID ("0x02230000").
    public static let systemUSBLocation: @Sendable (String) -> String? = { bsd in
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOBSDNameMatching(kIOMainPortDefault, 0, bsd))
        guard service != 0 else { return nil }
        defer { IOObjectRelease(service) }
        let options = IOOptionBits(kIORegistryIterateRecursively | kIORegistryIterateParents)
        guard let value = IORegistryEntrySearchCFProperty(service, kIOServicePlane, "locationID" as CFString, kCFAllocatorDefault, options) as? NSNumber
        else { return nil }
        return String(format: "0x%08x", value.uint32Value)
    }

    public static let systemAddresses: @Sendable () -> [InterfaceAddress] = {
        var list: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&list) == 0, let first = list else { return [] }
        defer { freeifaddrs(list) }
        var result: [InterfaceAddress] = []
        for pointer in sequence(first: first, next: { $0.pointee.ifa_next }) {
            let entry = pointer.pointee
            guard let address = entry.ifa_addr, (entry.ifa_flags & UInt32(IFF_UP)) != 0 else { continue }
            let family = Int32(address.pointee.sa_family)
            guard family == AF_INET || family == AF_INET6 else { continue }
            var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            guard getnameinfo(address, socklen_t(address.pointee.sa_len), &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST) == 0 else { continue }
            result.append(InterfaceAddress(interface: String(cString: entry.ifa_name),
                                           address: String(decoding: host.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self),
                                           isIPv6: family == AF_INET6))
        }
        return result
    }
}
