import Foundation
import Testing
@testable import MacScanCore

@Suite struct SystemInfoTests {
    static let profiler = """
    {
      "SPHardwareDataType" : [ { "_name" : "hardware_overview", "chip_type" : "Apple M4 Max", "machine_model" : "Mac16,5",
          "machine_name" : "MacBook Pro", "number_processors" : "proc 16:0:12:4", "physical_memory" : "48 GB", "serial_number" : "ABC123" } ],
      "SPSoftwareDataType" : [ { "_name" : "os_overview", "os_version" : "macOS 27.2.1 (26B131)", "uptime" : "up 1:2:3:4" } ],
      "SPPowerDataType" : [
        { "_name" : "spbattery_information",
          "sppower_battery_charge_info" : { "sppower_battery_fully_charged" : "FALSE", "sppower_battery_is_charging" : "FALSE", "sppower_battery_state_of_charge" : 80 },
          "sppower_battery_health_info" : { "sppower_battery_cycle_count" : 196, "sppower_battery_health" : "Good", "sppower_battery_health_maximum_capacity" : "89%" } },
        { "_name" : "sppower_ac_charger_information", "sppower_ac_charger_manufacturer" : "Apple Inc.", "sppower_ac_charger_name" : "140W USB-C Power Adapter",
          "sppower_ac_charger_watts" : "140", "sppower_battery_charger_connected" : "TRUE" } ],
      "SPUSBHostDataType" : [
        { "_items" : [
            { "_items" : [ { "_name" : "Ugreen Storage Device", "USBDeviceKeyLinkSpeed" : "5 Gb/s", "USBDeviceKeyVendorID" : "0x174c",
                             "USBDeviceKeyVendorName" : "Ugreen", "USBKeyLocationID" : "0x02230000" } ],
              "_name" : "USB3.0 Hub", "USBDeviceKeyLinkSpeed" : "5 Gb/s", "USBDeviceKeyVendorID" : "0x2109", "USBDeviceKeyVendorName" : "VIA Labs, Inc.",
              "USBKeyLocationID" : "0x02200000" } ],
          "_name" : "USB 3.1 Bus", "Driver" : "AppleT8132USBXHCI", "USBKeyLocationID" : "0x02000000" },
        { "_name" : "USB 3.1 Bus", "Driver" : "AppleT8132USBXHCI", "USBKeyLocationID" : "0x01000000" } ],
      "SPThunderboltDataType" : [ { "_name" : "thunderboltusb4_bus_0", "device_name_key" : "MacBook Pro",
          "receptacle_1_tag" : { "current_speed_key" : "Up to 120 Gb/s", "receptacle_status_key" : "receptacle_no_devices_connected" } } ],
      "SPDisplaysDataType" : [ { "_name" : "Apple M4 Max", "spdisplays_ndrvs" : [
          { "_name" : "Color LCD", "_spdisplays_pixels" : "3456 x 2234", "_spdisplays_resolution" : "1728 x 1117 @ 120.00Hz",
            "spdisplays_connection_type" : "spdisplays_internal", "spdisplays_main" : "spdisplays_yes" },
          { "_name" : "Smart M70F", "_spdisplays_pixels" : "3840 x 2160", "_spdisplays_resolution" : "1920 x 1080 @ 60.00Hz" } ] } ],
      "SPBluetoothDataType" : [ {
          "controller_properties" : { "controller_discoverable" : "attrib_off", "controller_state" : "attrib_on" },
          "device_connected" : [ { "Beats Studio Pro" : { "device_address" : "A0:00", "device_batteryLevelMain" : "100%", "device_minorType" : "Headphones" } },
                                 { "AirPods" : { "device_address" : "B0:00", "device_batteryLevelLeft" : "80%", "device_batteryLevelRight" : "90%" } } ],
          "device_not_connected" : [ { "JBL Clip 4" : { "device_address" : "D8:00", "device_minorType" : "Speaker" } } ] } ],
      "SPStorageDataType" : [
        { "_name" : "Data", "free_space_in_bytes" : 92692295680, "mount_point" : "/System/Volumes/Data", "size_in_bytes" : 994662584320, "writable" : "yes",
          "physical_drive" : { "is_internal_disk" : "yes", "protocol" : "Apple Fabric", "smart_status" : "Verified" } },
        { "_name" : "iOS 27.0 Simulator", "free_space_in_bytes" : 1, "mount_point" : "/Library/Developer/CoreSimulator/Volumes/iOS", "size_in_bytes" : 18559795200,
          "physical_drive" : { "is_internal_disk" : "no", "protocol" : "Disk Image" } },
        { "_name" : "External", "bsd_name" : "disk4s2", "free_space_in_bytes" : 1000, "mount_point" : "/Volumes/External", "size_in_bytes" : 511882428416, "writable" : "yes",
          "physical_drive" : { "is_internal_disk" : "no", "protocol" : "USB" } },
        { "_name" : "Macintosh HD", "free_space_in_bytes" : 92692295680, "mount_point" : "/", "size_in_bytes" : 994662584320, "writable" : "no",
          "physical_drive" : { "is_internal_disk" : "yes", "protocol" : "Apple Fabric", "smart_status" : "Verified" } } ],
      "SPNetworkDataType" : [ { "_name" : "Wi-Fi", "interface" : "en0" } ]
    }
    """

    static let ioreg = """
    <?xml version="1.0" encoding="UTF-8"?>
    <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
    <plist version="1.0"><array><dict>
      <key>ExternalConnected</key><true/>
      <key>AdapterDetails</key><dict><key>Name</key><string>140W USB-C Power Adapter</string><key>IsWireless</key><false/></dict>
      <key>PowerTelemetryData</key><dict><key>SystemPowerIn</key><integer>15090</integer></dict>
      <key>BatteryData</key><dict><key>DesignCapacity</key><integer>8579</integer></dict>
      <key>AppleRawMaxCapacity</key><integer>7105</integer>
    </dict></array></plist>
    """

    static let route = """
       route to: default
    destination: default
           mask: default
        gateway: 192.168.0.1
      interface: en0
    """

    static let dns = """
    resolver #1
      nameserver[0] : 8.8.8.8
      nameserver[1] : 1.1.1.1
    resolver #2
      nameserver[0] : 8.8.8.8
    """

    static let vpnList = """
    Available network connection services in the current set (*=enabled):
    * (Connected)      2005DE5B VPN (com.example) "Work VPN"     [VPN:com.example]
      (Invalid)        3005DE5B VPN (com.other) "Old VPN"     [VPN:com.other]
    """

    static let wifi = WiFiInfo(interface: "en0", powerOn: true, networkName: nil, connected: true, rssi: -48, noise: -93, channel: 153,
                               band: "5 GHz", width: "80 MHz", security: .wpa2, standard: "Wi-Fi 6 (802.11ax)", rateMbps: 1080, country: "CA")

    func scanner(wifi: WiFiInfo? = SystemInfoTests.wifi, addresses: [InterfaceAddress] = [
        InterfaceAddress(interface: "lo0", address: "127.0.0.1", isIPv6: false),
        InterfaceAddress(interface: "en0", address: "192.168.1.20", isIPv6: false),
        InterfaceAddress(interface: "en0", address: "fe80::1", isIPv6: true),
    ]) -> SystemInfoScanner {
        SystemInfoScanner(run: { tool, args in
            switch tool {
            case "/usr/sbin/system_profiler": PostureCommandOutput(text: Self.profiler)
            case "/usr/sbin/ioreg": PostureCommandOutput(text: Self.ioreg)
            case "/sbin/route": PostureCommandOutput(text: Self.route)
            case "/usr/sbin/scutil": PostureCommandOutput(text: args.first == "--dns" ? Self.dns : Self.vpnList)
            default: nil
            }
        }, wifi: { wifi }, addresses: { addresses }, usbLocation: { $0 == "disk4" ? "0x02230000" : nil }, now: { Date(timeIntervalSince1970: 1_000_000) })
    }

    @Test func readsTheWholeMac() async {
        let report = await scanner().scan()
        #expect(report.problem == nil)

        let mac = try! #require(report.mac)
        #expect(mac.name == "MacBook Pro" && mac.chip == "Apple M4 Max" && mac.memory == "48 GB")
        #expect(mac.cores == "16 cores (12 performance, 4 efficiency)")
        #expect(mac.serial == "ABC123")
        #expect(mac.bootedAt == Date(timeIntervalSince1970: 1_000_000 - (86_400 + 2 * 3_600 + 3 * 60 + 4)))

        #expect(report.battery == BatteryHealth(percent: 80, cycles: 196, condition: "Good", maxCapacity: 89, charging: false,
                                                fullyCharged: false, designMAh: 8579, fullMAh: 7105))
        #expect(report.charger == ChargerInfo(connected: true, name: "140W USB-C Power Adapter", watts: 140, maker: "Apple Inc.",
                                              wireless: false, drawingWatts: 15.09))

        // Simulator images and the duplicate Data volume are hidden; the startup disk comes first.
        #expect(report.disks.map(\.name) == ["Macintosh HD", "External"])
        #expect(report.disks[1].connection == "USB" && !report.disks[1].isInternal)

        #expect(report.usb.map(\.name) == ["USB3.0 Hub", "Ugreen Storage Device"])
        #expect(report.usb.map(\.depth) == [0, 1])
        #expect(report.usb[0].isHub && !report.usb[1].isHub)

        #expect(report.thunderbolt.count == 1 && report.thunderbolt[0].devices.isEmpty)
        #expect(report.displays.map(\.name) == ["Color LCD", "Smart M70F"])
        #expect(report.displays[0].builtIn && report.displays[0].main && !report.displays[1].builtIn)

        let bluetooth = try! #require(report.bluetooth)
        #expect(bluetooth.on && !bluetooth.discoverable)
        #expect(bluetooth.connected.map(\.battery) == ["100%", "L 80% · R 90%"])
        #expect(bluetooth.paired.map(\.name) == ["JBL Clip 4"])

        #expect(report.network.interfaces == [ActiveInterface(bsdName: "en0", name: "Wi-Fi", ipv4: ["192.168.1.20"])])
        #expect(report.network.router == "192.168.0.1")
        #expect(report.network.dns == ["8.8.8.8", "1.1.1.1"])
        #expect(report.network.vpns == ["Work VPN"] && report.network.vpnOn)
    }

    @Test func notesFlagRealProblems() async {
        var report = await scanner().scan()
        // External has 1000 bytes free.
        #expect(report.notes.map(\.text).contains { $0.hasPrefix("External is almost full") })
        #expect(!report.notes.contains { $0.text.hasPrefix("Macintosh HD") })

        report.wifi?.security = .wep
        report.wifi?.rssi = -80
        report.battery?.condition = "Service Recommended"
        let texts = report.notes.map(\.text)
        #expect(texts.contains { $0.hasPrefix("Wi-Fi uses WEP") })
        #expect(texts.contains { $0.hasPrefix("Wi-Fi signal is weak") })
        #expect(texts.contains { $0.hasPrefix("Battery: macOS says") })
    }

    @Test func tunnelCountsAsVPN() {
        let network = SystemInfoScanner.network(
            addresses: [InterfaceAddress(interface: "utun4", address: "10.8.0.2", isIPv6: false),
                        InterfaceAddress(interface: "en0", address: "192.168.0.5", isIPv6: false),
                        InterfaceAddress(interface: "utun0", address: "fe80::1", isIPv6: true)],
            services: nil, router: "192.168.0.1", routerInterface: "en0", dns: [], vpns: [])
        #expect(network.tunnel && network.vpnOn)
        #expect(network.interfaces.map(\.bsdName) == ["en0", "utun4"])
        #expect(network.interfaces[1].name == "VPN tunnel (utun4)")

        let plain = SystemInfoScanner.network(addresses: [InterfaceAddress(interface: "en0", address: "192.168.0.5", isIPv6: false)],
                                              services: nil, router: nil, routerInterface: "en0", dns: [], vpns: [])
        #expect(!plain.vpnOn)
    }

    @Test func noChargerAndNoBattery() {
        #expect(SystemInfoScanner.battery(power: [], ioreg: nil) == nil)
        let unplugged = SystemInfoScanner.charger(
            power: [["_name": "sppower_ac_charger_information", "sppower_battery_charger_connected": "FALSE"]], ioreg: nil)
        #expect(unplugged == ChargerInfo(connected: false, wireless: false))
    }

    @Test func badOutputIsAProblem() async {
        let report = await SystemInfoScanner(run: { _, _ in nil }, wifi: { nil }, addresses: { [] }).scan()
        #expect(report.problem != nil && report.mac == nil && report.disks.isEmpty)
    }

    @Test func wifiSecurityAndSignal() {
        #expect(WiFiSecurity.from(raw: 0) == .none && WiFiSecurity.none.isWeak)
        #expect(WiFiSecurity.from(raw: 4) == .wpa2 && !WiFiSecurity.wpa2.isWeak)
        #expect(WiFiSecurity.from(raw: 11) == .wpa3)
        #expect(WiFiSecurity.from(raw: Int.max) == .unknown)
        var wifi = Self.wifi
        #expect(wifi.signal == .excellent)
        wifi.rssi = -70
        #expect(wifi.signal == .fair)
    }

    @Test func reportTextLeavesOutTheSerial() async {
        let text = await scanner().scan().text
        #expect(text.contains("MacBook Pro (Mac16,5)"))
        #expect(text.contains("Charger: 140W USB-C Power Adapter, 140 W"))
        #expect(!text.contains("ABC123"))
    }

    @Test func drivesSitOnTheirUSBDevice() async {
        let report = await scanner().scan()
        let ugreen = try! #require(report.usb.first { $0.name == "Ugreen Storage Device" })
        #expect(report.drives(on: ugreen).map(\.name) == ["External"])
        #expect(report.drives(on: report.usb[0]).isEmpty)
        #expect(report.otherExternalDrives.isEmpty)
        #expect(report.disks.first { $0.name == "External" }?.wholeDisk == "disk4")
        #expect(!report.notes.contains { $0.text.contains("USB 2 speed") })

        var slow = report
        slow.usb[1].speed = "480 Mb/s"
        #expect(slow.notes.contains { $0.text == "Ugreen Storage Device runs at USB 2 speed (about 40 MB/s). Try a USB 3 cable or port." })

        var untraced = report
        untraced.disks[1].usbLocation = nil
        #expect(untraced.otherExternalDrives.map(\.name) == ["External"])
    }

    @Test func linkSpeedAndVerdict() {
        #expect(LinkSpeed.parse("5 Gb/s") == LinkSpeed(megabits: 5000))
        #expect(LinkSpeed.parse("480 Mb/s") == LinkSpeed(megabits: 480))
        #expect(LinkSpeed.parse("Up to 40 Gb/s") == LinkSpeed(megabits: 40000))
        #expect(LinkSpeed.parse("fast") == nil && LinkSpeed.parse(nil) == nil)
        #expect(LinkSpeed(megabits: 5000).practicalMBps == 500)

        let fast = DriveSpeedResult(writeMBps: 400, readMBps: 420, bytes: 1)
        #expect(fast.verdict(link: LinkSpeed(megabits: 5000)) == .linkLimit)
        #expect(fast.verdict(link: LinkSpeed(megabits: 40000)) == .driveLimit)
        #expect(DriveSpeedResult(writeMBps: 30, readMBps: 38, bytes: 1).verdict(link: LinkSpeed(megabits: 480)) == .slowLink)
        #expect(fast.verdict(link: nil) == .unknown)
    }

    func tempFolder() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("MacScanSpeed-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    @Test func speedTestMeasuresAndCleansUp() async throws {
        let folder = try tempFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let phases = Phases()
        let result = try await DriveSpeedTest(maxSeconds: 2, maxBytes: 16 << 20, minFree: 0, chunk: 1 << 20)
            .run(in: folder) { phase, _ in phases.add(phase) }
        #expect(result.bytes == 16 << 20)
        #expect(result.writeMBps > 0 && result.readMBps > 0)
        #expect(phases.seen.contains(.writing) && phases.seen.contains(.reading))
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path).isEmpty)
    }

    @Test func cancelledSpeedTestLeavesNothing() async throws {
        let folder = try tempFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let task = Task { try await DriveSpeedTest(maxSeconds: 30, maxBytes: 1 << 40, minFree: 0, chunk: 1 << 20).run(in: folder) }
        try await Task.sleep(for: .milliseconds(200))
        task.cancel()
        await #expect(throws: CancellationError.self) { try await task.value }
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path).isEmpty)
    }

    @Test func speedTestNeedsFreeSpace() async throws {
        let folder = try tempFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        await #expect(throws: DriveSpeedTestError.notEnoughSpace) {
            try await DriveSpeedTest(minFree: Int64.max).run(in: folder)
        }
    }

    /// Read-only look at this Mac: MACSCAN_SYSTEM_PROBE=1 swift test --filter realSystemProbe
    @Test(.enabled(if: ProcessInfo.processInfo.environment["MACSCAN_SYSTEM_PROBE"] != nil))
    func realSystemProbe() async {
        let start = Date()
        let report = await SystemInfoScanner().scan()
        print(report.text)
        for device in report.usb { for drive in report.drives(on: device) { print("drive on USB:", drive.name, "→", device.name, device.speed ?? "?") } }
        for drive in report.otherExternalDrives { print("untraced drive:", drive.name, drive.wholeDisk ?? "?", drive.usbLocation ?? "no location") }
        print("took \(Date().timeIntervalSince(start)) s")
        #expect(report.mac != nil)
    }
}

private final class Phases: @unchecked Sendable {
    private let lock = NSLock()
    private var list: Set<DriveSpeedTest.Phase> = []
    func add(_ phase: DriveSpeedTest.Phase) { lock.withLock { _ = list.insert(phase) } }
    var seen: Set<DriveSpeedTest.Phase> { lock.withLock { list } }
}
