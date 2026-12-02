# Changelog

All notable changes to MacScan are listed here. Versions follow [Semantic Versioning](https://semver.org).

## [1.3] - 2026-12-02

### New
- **Drives** section (⇧⌘G): every disk with its partitions and volumes, format, free space and health.
  Mount, unmount, eject, rename, and First Aid to check or repair a volume.
- **Erase and partition external drives**: pick APFS, Mac OS Extended, ExFAT or FAT32, and GUID or MBR,
  or split a drive into up to 4 parts. You type the drive's name to confirm. The startup disk and
  internal disks can't be erased here.

## [1.2] - 2026-12-02

### New
- **Updates from inside the app**: MacScan checks GitHub once a day and shows a bar when a new version
  is out. **Update Now** downloads it, checks it against GitHub's checksum, installs it and restarts.
  Turn it off in Settings › General, or use **MacScan › Check for Updates…**.
- The sidebar shows the version and a GitHub link at the bottom. Click the version to check for updates.

## [1.1] - 2026-12-02

### New
- **System** section (⇧⌘M): your Mac, battery health and charger, storage, USB and Thunderbolt,
  Wi-Fi, network, Bluetooth and displays in one place, with Copy Report.
- **Drive speed test**: test how fast a USB or Thunderbolt drive really writes and reads, and see
  whether the drive or the cable/port is the limit.
- Warnings for a worn battery, a failing or almost full disk, weak Wi-Fi security, and drives stuck
  at USB 2 speed.

## [1.0] - 2026-11-26

First public release.

### Scanning
- ClamAV signature scanning and YARA rules, including Apple's XProtect rules from your own macOS.
- App integrity and signer checks: code signature, Gatekeeper/notarization, self-signed apps, and apps
  that impersonate well-known publishers.
- Running Processes, Browser Extensions and Startup Items scans.
- Full Check, with a summary of what changed since the last check and a trend chart.

### Your Mac
- Security check (SIP, Gatekeeper, FileVault, firewall, updates, signs of tampering), Privacy
  permissions, Network, Disk Usage, Battery and Install sections.
- Quarantine, a complete uninstaller, and leftovers of removed apps.

### Optional
- Background scans (scheduled, new downloads, new startup items, new apps) and a menu bar icon.
- VirusTotal hash lookup with your own API key.

### Look
- Liquid Glass design.
- Universal build (Apple Silicon and Intel).

[1.2]: https://github.com/mohammadmotallebi/MacScan/releases/tag/v1.2
[1.1]: https://github.com/mohammadmotallebi/MacScan/releases/tag/v1.1
[1.0]: https://github.com/mohammadmotallebi/MacScan/releases/tag/v1.0
