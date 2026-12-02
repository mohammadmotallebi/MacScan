import Foundation
import Testing
@testable import MacScanCore

/// Records admin scripts and never runs them (these would be real diskutil commands).
final class FakeDriveAdmin: AdminRunner, @unchecked Sendable {
    var scripts: [String] = []
    var cancel = false
    func run(script: String, prompt: String) async throws -> String {
        scripts.append(script)
        if cancel { throw UninstallError.adminCancelled }
        return "Finished"
    }
}

/// Records diskutil calls and answers with canned output. Nothing reaches a real disk.
final class FakeDiskutil: @unchecked Sendable {
    var calls: [[String]] = []
    var exitCode: Int32 = 0
    var text = "Finished"
    var run: DriveOperations.LineRunner {
        { [self] _, args, _ in
            calls.append(args)
            return PostureCommandOutput(exitCode: exitCode, text: text)
        }
    }
}

@Suite struct DrivesTests {
    /// Real `diskutil list -plist` and `diskutil info -plist` answers from an M4 Max with a USB SSD
    /// (ExFAT, "External") and one simulator disk image, trimmed to the keys MacScan reads.
    static let fixture = #"""
{"infos": {"/": {"APFSContainerFree": 90216017920, "APFSPhysicalStores": [{"APFSPhysicalStore": "disk0s2"}], "BusProtocol": "Apple Fabric", "Ejectable": false, "Encryption": true, "FilesystemName": "APFS", "FilesystemUserVisibleName": "APFS", "FreeSpace": 0, "IORegistryEntryName": "com.apple.os.update-5EAEB3CC027918533FF72C50AB959F1FB19B7F17D4D1B9C09329E5C04E193F54", "Internal": true, "MediaName": "", "MountPoint": "/", "ParentWholeDisk": "disk3", "SMARTStatus": "Verified", "SolidState": true, "TotalSize": 994662584320, "VolumeName": "Macintosh HD", "Writable": false, "WritableMedia": false, "WritableVolume": false}, "disk0": {"BusProtocol": "Apple Fabric", "Ejectable": false, "FreeSpace": 0, "IORegistryEntryName": "APPLE SSD AP1024Z Media", "Internal": true, "MediaName": "APPLE SSD AP1024Z", "MountPoint": "", "ParentWholeDisk": "disk0", "SMARTStatus": "Verified", "SolidState": true, "TotalSize": 1000555581440, "VirtualOrPhysical": "Unknown", "VolumeName": "", "Writable": true, "WritableMedia": true, "WritableVolume": false}, "disk0s1": {"BusProtocol": "Apple Fabric", "Ejectable": false, "FreeSpace": 0, "IORegistryEntryName": "iBootSystemContainer", "Internal": true, "MediaName": "", "MountPoint": "", "ParentWholeDisk": "disk0", "SMARTStatus": "Verified", "SolidState": true, "TotalSize": 524288000, "VolumeName": "", "Writable": true, "WritableMedia": true, "WritableVolume": false}, "disk0s2": {"BusProtocol": "Apple Fabric", "Ejectable": false, "FreeSpace": 0, "IORegistryEntryName": "Container", "Internal": true, "MediaName": "", "MountPoint": "", "ParentWholeDisk": "disk0", "SMARTStatus": "Verified", "SolidState": true, "TotalSize": 994662584320, "VolumeName": "", "Writable": true, "WritableMedia": true, "WritableVolume": false}, "disk0s3": {"BusProtocol": "Apple Fabric", "Ejectable": false, "FreeSpace": 0, "IORegistryEntryName": "RecoveryOSContainer", "Internal": true, "MediaName": "", "MountPoint": "", "ParentWholeDisk": "disk0", "SMARTStatus": "Verified", "SolidState": true, "TotalSize": 5368664064, "VolumeName": "", "Writable": true, "WritableMedia": true, "WritableVolume": false}, "disk1": {"APFSPhysicalStores": [{"APFSPhysicalStore": "disk0s1"}], "BusProtocol": "Apple Fabric", "Ejectable": false, "FreeSpace": 0, "IORegistryEntryName": "AppleAPFSMedia", "Internal": true, "MediaName": "APPLE SSD AP1024Z", "MountPoint": "", "ParentWholeDisk": "disk1", "SMARTStatus": "Verified", "SolidState": true, "TotalSize": 524288000, "VirtualOrPhysical": "Virtual", "VolumeName": "", "Writable": true, "WritableMedia": true, "WritableVolume": false}, "disk1s1": {"APFSContainerFree": 504184832, "APFSPhysicalStores": [{"APFSPhysicalStore": "disk0s1"}], "BusProtocol": "Apple Fabric", "Ejectable": false, "Encryption": false, "FilesystemName": "APFS", "FilesystemUserVisibleName": "APFS", "FreeSpace": 0, "IORegistryEntryName": "iSCPreboot", "Internal": true, "MediaName": "", "MountPoint": "/System/Volumes/iSCPreboot", "ParentWholeDisk": "disk1", "SMARTStatus": "Verified", "SolidState": true, "TotalSize": 524288000, "VolumeName": "iSCPreboot", "Writable": true, "WritableMedia": true, "WritableVolume": true}, "disk1s2": {"APFSContainerFree": 504184832, "APFSPhysicalStores": [{"APFSPhysicalStore": "disk0s1"}], "BusProtocol": "Apple Fabric", "Ejectable": false, "Encryption": false, "FilesystemName": "APFS", "FilesystemUserVisibleName": "APFS", "FreeSpace": 0, "IORegistryEntryName": "xART", "Internal": true, "MediaName": "", "MountPoint": "/System/Volumes/xarts", "ParentWholeDisk": "disk1", "SMARTStatus": "Verified", "SolidState": true, "TotalSize": 524288000, "VolumeName": "xART", "Writable": true, "WritableMedia": true, "WritableVolume": true}, "disk1s3": {"APFSContainerFree": 504184832, "APFSPhysicalStores": [{"APFSPhysicalStore": "disk0s1"}], "BusProtocol": "Apple Fabric", "Ejectable": false, "Encryption": false, "FilesystemName": "APFS", "FilesystemUserVisibleName": "APFS", "FreeSpace": 0, "IORegistryEntryName": "Hardware", "Internal": true, "MediaName": "", "MountPoint": "/System/Volumes/Hardware", "ParentWholeDisk": "disk1", "SMARTStatus": "Verified", "SolidState": true, "TotalSize": 524288000, "VolumeName": "Hardware", "Writable": true, "WritableMedia": true, "WritableVolume": true}, "disk1s4": {"APFSContainerFree": 504184832, "APFSPhysicalStores": [{"APFSPhysicalStore": "disk0s1"}], "BusProtocol": "Apple Fabric", "Ejectable": false, "Encryption": false, "FilesystemName": "APFS", "FilesystemUserVisibleName": "APFS", "FreeSpace": 0, "IORegistryEntryName": "Recovery", "Internal": true, "MediaName": "", "MountPoint": "", "ParentWholeDisk": "disk1", "SMARTStatus": "Verified", "SolidState": true, "TotalSize": 524288000, "VolumeName": "Recovery", "Writable": true, "WritableMedia": true, "WritableVolume": false}, "disk2": {"APFSPhysicalStores": [{"APFSPhysicalStore": "disk0s3"}], "BusProtocol": "Apple Fabric", "Ejectable": false, "FreeSpace": 0, "IORegistryEntryName": "AppleAPFSMedia", "Internal": true, "MediaName": "APPLE SSD AP1024Z", "MountPoint": "", "ParentWholeDisk": "disk2", "SMARTStatus": "Verified", "SolidState": true, "TotalSize": 5368664064, "VirtualOrPhysical": "Virtual", "VolumeName": "", "Writable": true, "WritableMedia": true, "WritableVolume": false}, "disk2s1": {"APFSContainerFree": 2784788480, "APFSPhysicalStores": [{"APFSPhysicalStore": "disk0s3"}], "BusProtocol": "Apple Fabric", "Ejectable": false, "Encryption": false, "FilesystemName": "APFS", "FilesystemUserVisibleName": "APFS", "FreeSpace": 0, "IORegistryEntryName": "Recovery", "Internal": true, "MediaName": "", "MountPoint": "", "ParentWholeDisk": "disk2", "SMARTStatus": "Verified", "SolidState": true, "TotalSize": 5368664064, "VolumeName": "Recovery", "Writable": true, "WritableMedia": true, "WritableVolume": false}, "disk2s2": {"APFSContainerFree": 2784788480, "APFSPhysicalStores": [{"APFSPhysicalStore": "disk0s3"}], "BusProtocol": "Apple Fabric", "Ejectable": false, "Encryption": false, "FilesystemName": "APFS", "FilesystemUserVisibleName": "APFS", "FreeSpace": 0, "IORegistryEntryName": "Update", "Internal": true, "MediaName": "", "MountPoint": "", "ParentWholeDisk": "disk2", "SMARTStatus": "Verified", "SolidState": true, "TotalSize": 5368664064, "VolumeName": "Update", "Writable": true, "WritableMedia": true, "WritableVolume": false}, "disk3": {"APFSPhysicalStores": [{"APFSPhysicalStore": "disk0s2"}], "BusProtocol": "Apple Fabric", "Ejectable": false, "FreeSpace": 0, "IORegistryEntryName": "AppleAPFSMedia", "Internal": true, "MediaName": "APPLE SSD AP1024Z", "MountPoint": "", "ParentWholeDisk": "disk3", "SMARTStatus": "Verified", "SolidState": true, "TotalSize": 994662584320, "VirtualOrPhysical": "Virtual", "VolumeName": "", "Writable": true, "WritableMedia": true, "WritableVolume": false}, "disk3s1": {"APFSContainerFree": 90218246144, "APFSPhysicalStores": [{"APFSPhysicalStore": "disk0s2"}], "BusProtocol": "Apple Fabric", "Ejectable": false, "Encryption": true, "FilesystemName": "APFS", "FilesystemUserVisibleName": "APFS", "FreeSpace": 0, "IORegistryEntryName": "Macintosh HD", "Internal": true, "MediaName": "", "MountPoint": "", "ParentWholeDisk": "disk3", "SMARTStatus": "Verified", "SolidState": true, "TotalSize": 994662584320, "VolumeName": "Macintosh HD", "Writable": true, "WritableMedia": true, "WritableVolume": false}, "disk3s1s1": {"APFSContainerFree": 90218246144, "APFSPhysicalStores": [{"APFSPhysicalStore": "disk0s2"}], "BusProtocol": "Apple Fabric", "Ejectable": false, "Encryption": true, "FilesystemName": "APFS", "FilesystemUserVisibleName": "APFS", "FreeSpace": 0, "IORegistryEntryName": "com.apple.os.update-5EAEB3CC027918533FF72C50AB959F1FB19B7F17D4D1B9C09329E5C04E193F54", "Internal": true, "MediaName": "", "MountPoint": "/", "ParentWholeDisk": "disk3", "SMARTStatus": "Verified", "SolidState": true, "TotalSize": 994662584320, "VolumeName": "Macintosh HD", "Writable": false, "WritableMedia": false, "WritableVolume": false}, "disk3s2": {"APFSContainerFree": 90218246144, "APFSPhysicalStores": [{"APFSPhysicalStore": "disk0s2"}], "BusProtocol": "Apple Fabric", "Ejectable": false, "Encryption": false, "FilesystemName": "APFS", "FilesystemUserVisibleName": "APFS", "FreeSpace": 0, "IORegistryEntryName": "Preboot", "Internal": true, "MediaName": "", "MountPoint": "/System/Volumes/Preboot", "ParentWholeDisk": "disk3", "SMARTStatus": "Verified", "SolidState": true, "TotalSize": 994662584320, "VolumeName": "Preboot", "Writable": true, "WritableMedia": true, "WritableVolume": true}, "disk3s3": {"APFSContainerFree": 90218246144, "APFSPhysicalStores": [{"APFSPhysicalStore": "disk0s2"}], "BusProtocol": "Apple Fabric", "Ejectable": false, "Encryption": false, "FilesystemName": "APFS", "FilesystemUserVisibleName": "APFS", "FreeSpace": 0, "IORegistryEntryName": "Recovery", "Internal": true, "MediaName": "", "MountPoint": "", "ParentWholeDisk": "disk3", "SMARTStatus": "Verified", "SolidState": true, "TotalSize": 994662584320, "VolumeName": "Recovery", "Writable": true, "WritableMedia": true, "WritableVolume": false}, "disk3s4": {"APFSContainerFree": 90218246144, "APFSPhysicalStores": [{"APFSPhysicalStore": "disk0s2"}], "BusProtocol": "Apple Fabric", "Ejectable": false, "Encryption": false, "FilesystemName": "APFS", "FilesystemUserVisibleName": "APFS", "FreeSpace": 0, "IORegistryEntryName": "Update", "Internal": true, "MediaName": "", "MountPoint": "/System/Volumes/Update", "ParentWholeDisk": "disk3", "SMARTStatus": "Verified", "SolidState": true, "TotalSize": 994662584320, "VolumeName": "Update", "Writable": true, "WritableMedia": true, "WritableVolume": true}, "disk3s5": {"APFSContainerFree": 90218246144, "APFSPhysicalStores": [{"APFSPhysicalStore": "disk0s2"}], "BusProtocol": "Apple Fabric", "Ejectable": false, "Encryption": true, "FilesystemName": "APFS", "FilesystemUserVisibleName": "APFS", "FreeSpace": 0, "IORegistryEntryName": "Data", "Internal": true, "MediaName": "", "MountPoint": "/System/Volumes/Data", "ParentWholeDisk": "disk3", "SMARTStatus": "Verified", "SolidState": true, "TotalSize": 994662584320, "VolumeName": "Data", "Writable": true, "WritableMedia": true, "WritableVolume": true}, "disk3s6": {"APFSContainerFree": 90218246144, "APFSPhysicalStores": [{"APFSPhysicalStore": "disk0s2"}], "BusProtocol": "Apple Fabric", "Ejectable": false, "Encryption": false, "FilesystemName": "APFS", "FilesystemUserVisibleName": "APFS", "FreeSpace": 0, "IORegistryEntryName": "VM", "Internal": true, "MediaName": "", "MountPoint": "/System/Volumes/VM", "ParentWholeDisk": "disk3", "SMARTStatus": "Verified", "SolidState": true, "TotalSize": 994662584320, "VolumeName": "VM", "Writable": true, "WritableMedia": true, "WritableVolume": true}, "disk4": {"BusProtocol": "USB", "Ejectable": true, "FreeSpace": 0, "IORegistryEntryName": "ADATA SU 800 Media", "Internal": false, "MediaName": "800", "MountPoint": "", "ParentWholeDisk": "disk4", "SMARTStatus": "Verified", "SolidState": true, "TotalSize": 512110190592, "VirtualOrPhysical": "Physical", "VolumeName": "", "Writable": true, "WritableMedia": true, "WritableVolume": false}, "disk4s1": {"BusProtocol": "USB", "Ejectable": true, "FilesystemName": "MS-DOS FAT32", "FilesystemUserVisibleName": "MS-DOS (FAT32)", "FreeSpace": 0, "IORegistryEntryName": "EFI System Partition", "Internal": false, "MediaName": "", "MountPoint": "", "ParentWholeDisk": "disk4", "SMARTStatus": "Verified", "SolidState": true, "TotalSize": 209715200, "VolumeName": "EFI", "Writable": true, "WritableMedia": true, "WritableVolume": false}, "disk4s2": {"BusProtocol": "USB", "Ejectable": true, "FilesystemName": "ExFAT", "FilesystemUserVisibleName": "ExFAT", "FreeSpace": 18355847168, "IORegistryEntryName": "Untitled 2", "Internal": false, "MediaName": "", "MountPoint": "/Volumes/External", "ParentWholeDisk": "disk4", "SMARTStatus": "Verified", "SolidState": true, "TotalSize": 511882428416, "VolumeName": "External", "Writable": true, "WritableMedia": true, "WritableVolume": true}, "disk6": {"BusProtocol": "Disk Image", "Ejectable": true, "FreeSpace": 0, "IORegistryEntryName": "Apple Disk Image Media", "Internal": false, "MediaName": "Disk Image", "MountPoint": "", "ParentWholeDisk": "disk6", "SMARTStatus": "Not Supported", "SolidState": true, "TotalSize": 18559829504, "VirtualOrPhysical": "Virtual", "VolumeName": "", "Writable": false, "WritableMedia": false, "WritableVolume": false}, "disk6s1": {"BusProtocol": "Disk Image", "Ejectable": true, "FreeSpace": 0, "IORegistryEntryName": "Untitled 1", "Internal": false, "MediaName": "", "MountPoint": "", "ParentWholeDisk": "disk6", "SMARTStatus": "Not Supported", "SolidState": true, "TotalSize": 18559795200, "VolumeName": "", "Writable": false, "WritableMedia": false, "WritableVolume": false}, "disk7": {"APFSPhysicalStores": [{"APFSPhysicalStore": "disk6s1"}], "BusProtocol": "Disk Image", "Ejectable": true, "FreeSpace": 0, "IORegistryEntryName": "AppleAPFSMedia", "Internal": false, "MediaName": "Disk Image", "MountPoint": "", "ParentWholeDisk": "disk7", "SMARTStatus": "Not Supported", "SolidState": true, "TotalSize": 18559795200, "VirtualOrPhysical": "Virtual", "VolumeName": "", "Writable": false, "WritableMedia": false, "WritableVolume": false}, "disk7s1": {"APFSContainerFree": 503599104, "APFSPhysicalStores": [{"APFSPhysicalStore": "disk6s1"}], "BusProtocol": "Disk Image", "Ejectable": true, "Encryption": false, "FilesystemName": "APFS", "FilesystemUserVisibleName": "APFS", "FreeSpace": 0, "IORegistryEntryName": "iOS 27.0 Simulator", "Internal": false, "MediaName": "", "MountPoint": "/Library/Developer/CoreSimulator/Volumes/iOS_24A434", "ParentWholeDisk": "disk7", "SMARTStatus": "Not Supported", "SolidState": true, "TotalSize": 18559795200, "VolumeName": "iOS 27.0 Simulator", "Writable": false, "WritableMedia": false, "WritableVolume": false}}, "list": {"AllDisksAndPartitions": [{"Content": "GUID_partition_scheme", "DeviceIdentifier": "disk0", "OSInternal": false, "Partitions": [{"Content": "Apple_APFS_ISC", "DeviceIdentifier": "disk0s1", "Size": 524288000}, {"Content": "Apple_APFS", "DeviceIdentifier": "disk0s2", "Size": 994662584320}, {"Content": "Apple_APFS_Recovery", "DeviceIdentifier": "disk0s3", "Size": 5368664064}], "Size": 1000555581440}, {"APFSPhysicalStores": [{"DeviceIdentifier": "disk0s1"}], "APFSVolumes": [{"CapacityInUse": 6127616, "DeviceIdentifier": "disk1s1", "MountPoint": "/System/Volumes/iSCPreboot", "MountedSnapshots": [], "OSInternal": true, "Size": 524288000, "VolumeName": "iSCPreboot"}, {"CapacityInUse": 6311936, "DeviceIdentifier": "disk1s2", "MountPoint": "/System/Volumes/xarts", "MountedSnapshots": [], "OSInternal": true, "Size": 524288000, "VolumeName": "xART"}, {"CapacityInUse": 2686976, "DeviceIdentifier": "disk1s3", "MountPoint": "/System/Volumes/Hardware", "MountedSnapshots": [], "OSInternal": true, "Size": 524288000, "VolumeName": "Hardware"}, {"CapacityInUse": 20480, "DeviceIdentifier": "disk1s4", "MountedSnapshots": [], "OSInternal": true, "Size": 524288000, "VolumeName": "Recovery"}], "Content": "Apple_APFS_Container", "DeviceIdentifier": "disk1", "OSInternal": true, "Partitions": [], "Size": 524288000}, {"APFSPhysicalStores": [{"DeviceIdentifier": "disk0s3"}], "APFSVolumes": [{"CapacityInUse": 2562502656, "DeviceIdentifier": "disk2s1", "MountedSnapshots": [], "OSInternal": true, "Size": 5368664064, "VolumeName": "Recovery"}, {"CapacityInUse": 1630208, "DeviceIdentifier": "disk2s2", "MountedSnapshots": [], "OSInternal": true, "Size": 5368664064, "VolumeName": "Update"}], "Content": "Apple_APFS_Container", "DeviceIdentifier": "disk2", "OSInternal": true, "Partitions": [], "Size": 5368664064}, {"APFSPhysicalStores": [{"DeviceIdentifier": "disk0s2"}], "APFSVolumes": [{"CapacityInUse": 13761904640, "DeviceIdentifier": "disk3s1", "MountedSnapshots": [{"Sealed": "Yes", "SnapshotBSD": "disk3s1s1", "SnapshotMountPoint": "/"}], "OSInternal": false, "Size": 994662584320, "VolumeName": "Macintosh HD"}, {"CapacityInUse": 13761904640, "DeviceIdentifier": "disk3s1s1", "MountPoint": "/", "OSInternal": false, "Size": 994662584320, "VolumeName": "Macintosh HD"}, {"CapacityInUse": 9683845120, "DeviceIdentifier": "disk3s2", "MountPoint": "/System/Volumes/Preboot", "MountedSnapshots": [], "OSInternal": false, "Size": 994662584320, "VolumeName": "Preboot"}, {"CapacityInUse": 1525837824, "DeviceIdentifier": "disk3s3", "MountedSnapshots": [], "OSInternal": false, "Size": 994662584320, "VolumeName": "Recovery"}, {"CapacityInUse": 27201536, "DeviceIdentifier": "disk3s4", "MountPoint": "/System/Volumes/Update", "MountedSnapshots": [], "OSInternal": true, "Size": 994662584320, "VolumeName": "Update"}, {"CapacityInUse": 876015513600, "DeviceIdentifier": "disk3s5", "MountPoint": "/System/Volumes/Data", "MountedSnapshots": [], "OSInternal": false, "Size": 994662584320, "VolumeName": "Data"}, {"CapacityInUse": 3222290432, "DeviceIdentifier": "disk3s6", "MountPoint": "/System/Volumes/VM", "MountedSnapshots": [], "OSInternal": false, "Size": 994662584320, "VolumeName": "VM"}], "Content": "Apple_APFS_Container", "DeviceIdentifier": "disk3", "OSInternal": false, "Partitions": [], "Size": 994662584320}, {"Content": "GUID_partition_scheme", "DeviceIdentifier": "disk4", "OSInternal": false, "Partitions": [{"Content": "EFI", "DeviceIdentifier": "disk4s1", "Size": 209715200, "VolumeName": "EFI"}, {"Content": "Microsoft Basic Data", "DeviceIdentifier": "disk4s2", "MountPoint": "/Volumes/External", "Size": 511899074560, "VolumeName": "External"}], "Size": 512110190592}, {"Content": "GUID_partition_scheme", "DeviceIdentifier": "disk6", "OSInternal": false, "Partitions": [{"Content": "Apple_APFS", "DeviceIdentifier": "disk6s1", "Size": 18559795200}], "Size": 18559829504}, {"APFSPhysicalStores": [{"DeviceIdentifier": "disk6s1"}], "APFSVolumes": [{"CapacityInUse": 18008752128, "DeviceIdentifier": "disk7s1", "MountPoint": "/Library/Developer/CoreSimulator/Volumes/iOS_24A434", "MountedSnapshots": [], "OSInternal": false, "Size": 18559795200, "VolumeName": "iOS 27.0 Simulator"}], "Content": "Apple_APFS_Container", "DeviceIdentifier": "disk7", "OSInternal": false, "Partitions": [], "Size": 18559795200}]}}
"""#

    static func load() -> (list: [String: Any], infos: [String: [String: Any]]) {
        let json = try! JSONSerialization.jsonObject(with: Data(fixture.utf8)) as! [String: Any]
        return (json["list"] as! [String: Any], json["infos"] as! [String: [String: Any]])
    }

    static func disks() -> [DriveDisk] {
        let (list, infos) = load()
        return DriveReader.build(list: list, infos: infos)
    }

    /// A reader that answers from the fixture, as XML plists like the real tool.
    static func reader(changing: (inout [String: [String: Any]]) -> Void = { _ in }) -> DriveReader {
        var (list, infos) = load()
        changing(&infos)
        func xml(_ object: Any) -> String {
            String(decoding: try! PropertyListSerialization.data(fromPropertyList: object, format: .xml, options: 0), as: UTF8.self)
        }
        let listText = xml(list)
        let infoTexts = infos.mapValues { xml($0) }
        return DriveReader { _, args in
            if args.first == "list" { return PostureCommandOutput(text: listText) }
            return infoTexts[args.last ?? ""].map { PostureCommandOutput(text: $0) }
        }
    }

    @Test func readsDisksInOrder() {
        let disks = Self.disks()
        #expect(disks.map(\.id) == ["disk0", "disk4", "disk6"])
        let mac = disks[0]
        #expect(mac.holdsStartup && mac.isInternal && mac.scheme == "GUID")
        #expect(mac.eraseBlocker != nil)
        let volumes = mac.allVolumes.filter { !$0.isSystem }
        #expect(volumes.map(\.name) == ["Macintosh HD", "Data"])
        #expect(volumes[0].isStartup && volumes[0].mountPoint == "/")
        #expect(volumes[1].mountPoint == "/System/Volumes/Data")
        #expect(!mac.partitions.contains { $0.volumes.contains { $0.id.hasSuffix("s1s1") } }, "snapshots aren't volumes")
        #expect(mac.partitions.filter { !$0.isHidden }.count == 1)
    }

    @Test func readsExternalDrive() {
        let usb = Self.disks()[1]
        #expect(usb.kind == "USB" && !usb.isInternal && usb.isEjectable && usb.scheme == "GUID")
        #expect(usb.eraseBlocker == nil)
        #expect(usb.smart == "Verified")
        #expect(usb.partitions.map(\.content) == ["EFI", "Microsoft Basic Data"])
        #expect(usb.partitions[0].isHidden)
        let volume = usb.partitions[1].volumes[0]
        #expect(volume.name == "External" && volume.fileSystem == "ExFAT" && volume.mountPoint == "/Volumes/External")
        #expect(volume.free == 18_355_847_168 && volume.canRename)
        #expect(usb.partitions[1].title == "External")
    }

    @Test func diskImageLast() {
        let image = Self.disks()[2]
        #expect(image.isDiskImage && image.kind == "Disk image")
    }

    @Test func formatNames() {
        #expect(DriveFormat.fat32.problem(withName: "MY USB") == nil)
        #expect(DriveFormat.fat32.problem(withName: "TOO LONG NAME") != nil)
        #expect(DriveFormat.fat32.problem(withName: "Café") != nil)
        #expect(DriveFormat.fat32.cleaned(" camera ") == "CAMERA")
        #expect(DriveFormat.exfat.problem(withName: "Backup Drive") == nil)
        #expect(DriveFormat.apfs.problem(withName: "a:b") != nil)
        #expect(DriveFormat.apfs.problem(withName: "  ") != nil)
        #expect(DriveFormat(fileSystem: "MS-DOS FAT32") == .fat32)
        #expect(DriveFormat(fileSystem: "ExFAT") == .exfat)
        #expect(DriveFormat(fileSystem: "Journaled HFS+") == .macExtended)
        #expect(DriveFormat(fileSystem: "APFS (Encrypted)") == .apfs)
        #expect(DriveFormat(fileSystem: "NTFS") == nil)
    }

    @Test func partitionPlanChecks() {
        let gb: Int64 = 1_000_000_000
        var plan = PartitionPlan(scheme: .guid, parts: [.init(name: "Mac", format: .apfs, size: 200 * gb),
                                                         .init(name: "Share", format: .exfat, size: 300 * gb)])
        #expect(plan.problem(diskSize: 512 * gb) == nil)
        #expect(plan.problem(diskSize: 400 * gb) != nil, "too big")
        plan.scheme = .mbr
        #expect(plan.problem(diskSize: 512 * gb) == "APFS needs the GUID Partition Map.")
        plan = PartitionPlan(scheme: .guid, parts: [.init(name: "A", format: .exfat, size: gb), .init(name: "a", format: .exfat, size: gb)])
        #expect(plan.problem(diskSize: 512 * gb) == "Give each partition its own name.")
        plan.parts[1] = .init(name: "B", format: .exfat, size: 1000)
        #expect(plan.problem(diskSize: 512 * gb)?.contains("too small") == true)
        #expect(PartitionPlan(scheme: .guid, parts: []).problem(diskSize: gb) != nil)
    }

    @Test func diskutilArguments() {
        #expect(DriveAction.erase("disk4", format: .fat32, name: "cam", scheme: .mbr).arguments
                == ["eraseDisk", "MS-DOS FAT32", "CAM", "MBR", "disk4"])
        let plan = PartitionPlan(scheme: .guid, parts: [.init(name: "Mac", format: .apfs, size: 200_000_000_000),
                                                        .init(name: "Share", format: .exfat, size: 300_000_000_000)])
        #expect(DriveAction.partition("disk4", plan).arguments
                == ["partitionDisk", "disk4", "2", "GPT", "APFS", "Mac", "200000000000B", "ExFAT", "Share", "R"])
        #expect(DriveAction.rename("disk4s2", to: "New").arguments == ["rename", "disk4s2", "New"])
        #expect(DriveAction.erase("disk4", format: .apfs, name: "x", scheme: .guid).destroysData)
        #expect(!DriveAction.eject("disk4").destroysData)
    }

    @Test func refusesStartupAndInternalDisks() async {
        let fake = FakeDiskutil()
        let ops = DriveOperations(run: fake.run, reader: Self.reader(), admin: FakeDriveAdmin())
        let mac = Self.disks()[0]
        await #expect(throws: DriveError.self) {
            try await ops.perform(.erase(mac.id, format: .apfs, name: "X", scheme: .guid), disk: mac)
        }
        await #expect(throws: DriveError.self) {
            try await ops.perform(.erase("disk0", format: .apfs, name: "X", scheme: .guid), disk: nil)
        }
        let usb = Self.disks()[1]
        await #expect(throws: DriveError.self, "the disk shown must be the target") {
            try await ops.perform(.erase("disk0", format: .apfs, name: "X", scheme: .guid), disk: usb)
        }
        #expect(fake.calls.isEmpty, "diskutil was never run")
    }

    @Test func erasesOnlyTheSameDrive() async throws {
        let usb = Self.disks()[1]
        let fake = FakeDiskutil()
        try await DriveOperations(run: fake.run, reader: Self.reader(), admin: FakeDriveAdmin())
            .perform(.erase(usb.id, format: .exfat, name: "Stick", scheme: .guid), disk: usb)
        #expect(fake.calls == [["eraseDisk", "ExFAT", "Stick", "GPT", "disk4"]])

        // Another drive took disk4's place: refuse.
        let swapped = Self.reader { $0["disk4"]?["IORegistryEntryName"] = "Other Drive Media" }
        let fake2 = FakeDiskutil()
        await #expect(throws: DriveError.changed) {
            try await DriveOperations(run: fake2.run, reader: swapped, admin: FakeDriveAdmin())
                .perform(.erase(usb.id, format: .exfat, name: "Stick", scheme: .guid), disk: usb)
        }
        // The drive now reports as internal: refuse.
        let internalNow = Self.reader { $0["disk4"]?["Internal"] = true }
        await #expect(throws: DriveError.self) {
            try await DriveOperations(run: fake2.run, reader: internalNow, admin: FakeDriveAdmin())
                .perform(.erase(usb.id, format: .exfat, name: "Stick", scheme: .guid), disk: usb)
        }
        #expect(fake2.calls.isEmpty)
    }

    @Test func asksForPasswordWhenNeeded() async throws {
        let fake = FakeDiskutil()
        fake.exitCode = 1
        fake.text = "Error: -69888: Couldn't unmount disk. This operation must be run as root"
        let admin = FakeDriveAdmin()
        try await DriveOperations(run: fake.run, reader: Self.reader(), admin: admin).perform(.repair("disk4s2"), disk: nil)
        #expect(admin.scripts == ["'/usr/sbin/diskutil' 'repairVolume' 'disk4s2'"])

        admin.cancel = true
        await #expect(throws: DriveError.cancelled) {
            try await DriveOperations(run: fake.run, reader: Self.reader(), admin: admin).perform(.repair("disk4s2"), disk: nil)
        }
    }

    @Test func reportsDiskutilError() async {
        let fake = FakeDiskutil()
        fake.exitCode = 1
        fake.text = "Started file system verification on disk4s2\nError: -69842: Couldn't open device"
        await #expect(throws: DriveError.failed("Error: -69842: Couldn't open device")) {
            try await DriveOperations(run: fake.run, reader: Self.reader(), admin: FakeDriveAdmin()).perform(.verify("disk4s2"), disk: nil)
        }
    }

    @Test func readerParsesPlistText() async {
        let report = await Self.reader().read()
        #expect(report.problem == nil)
        #expect(report.disks.map(\.id) == ["disk0", "disk4", "disk6"])
    }

    /// Real erase and partition, but ONLY on a throwaway disk image made in a temp folder:
    /// MACSCAN_DRIVES_IMAGE_PROBE=1 swift test --filter diskImageProbe
    @Test(.enabled(if: ProcessInfo.processInfo.environment["MACSCAN_DRIVES_IMAGE_PROBE"] != nil))
    func diskImageProbe() async throws {
        let dir = try TempDir()
        let image = dir.url.appendingPathComponent("probe.dmg")
        let create = try await ProcessRunner.run(URL(fileURLWithPath: "/usr/bin/hdiutil"),
            ["create", "-size", "400m", "-layout", "GPTSPUD", "-fs", "ExFAT", "-volname", "PROBE", image.path])
        try #require(create.exitCode == 0, "\(create.stderr)")
        let attach = try await ProcessRunner.run(URL(fileURLWithPath: "/usr/bin/hdiutil"), ["attach", "-nomount", "-plist", image.path])
        let plist = try #require(DriveReader.plist(attach.stdout))
        let devices = (plist["system-entities"] as? [[String: Any]] ?? []).compactMap { $0["dev-entry"] as? String }
        let whole = try #require(devices.min { $0.count < $1.count }).replacingOccurrences(of: "/dev/", with: "")
        defer {
            // Already gone after the eject below; this cleans up when a step fails.
            let detach = Process()
            detach.executableURL = URL(fileURLWithPath: "/usr/bin/hdiutil")
            detach.arguments = ["detach", "-force", whole]
            detach.standardError = FileHandle.nullDevice
            detach.standardOutput = FileHandle.nullDevice
            try? detach.run()
            detach.waitUntilExit()
        }

        let ops = DriveOperations()
        func disk() async throws -> DriveDisk { try #require(await DriveReader().read().disks.first { $0.id == whole }) }
        // Safety: stop unless the target really is the image just made.
        var target = try await disk()
        try #require(target.isDiskImage && !target.isInternal && !target.holdsStartup && target.size < 500_000_000)

        try await ops.perform(.erase(whole, format: .apfs, name: "Probe A", scheme: .guid), disk: target)
        target = try await disk()
        let apfs = target.allVolumes.filter { !$0.isSystem }
        #expect(apfs.map(\.name) == ["Probe A"] && apfs.first?.fileSystem == "APFS")

        let plan = PartitionPlan(scheme: .mbr, parts: [.init(name: "one", format: .fat32, size: 150_000_000),
                                                       .init(name: "Two", format: .exfat, size: 150_000_000)])
        #expect(plan.problem(diskSize: target.size) == nil)
        try await ops.perform(.partition(whole, plan), disk: target)
        target = try await disk()
        #expect(target.scheme == "MBR")
        let names = target.allVolumes.map(\.name)
        #expect(names == ["ONE", "Two"], "\(names)")
        #expect(target.allVolumes.map(\.fileSystem) == ["MS-DOS FAT32", "ExFAT"], "\(target.allVolumes.map(\.fileSystem))")

        let two = try #require(target.allVolumes.last)
        try await ops.perform(.rename(two.id, to: "Renamed"), disk: nil)
        try await ops.perform(.verify(two.id), disk: nil)
        try await ops.perform(.unmount(two.id), disk: nil)
        #expect(try await disk().allVolumes.last?.isMounted == false)
        try await ops.perform(.mount(two.id), disk: nil)
        #expect(try await disk().allVolumes.last?.name == "Renamed")
        try await ops.perform(.eject(whole), disk: nil)
        #expect(await DriveReader().read().disks.contains { $0.id == whole } == false)
    }
}
