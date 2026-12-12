// SPDX-License-Identifier: GPL-3.0-only
//
//  StatusBarStore.swift
//  Status bar overrides via hotd0g.
//
//  SpringBoard reads /var/mobile/Library/SpringBoard/statusBarOverrides directly
//  (it is not a cfprefs domain), so unlike the SpringBoard preference keys this
//  can be written through the same hotd0g Library lease the Wallet cards use, and
//  it actually takes effect after a respring.
//

import Foundation

enum StatusBarStoreError: LocalizedError {
    case lease(String)
    case io(String)

    var errorDescription: String? {
        switch self {
        case .lease(let s): return L("Could not obtain access: ") + s
        case .io(let s): return L("Read/write failed: ") + s
        }
    }
}

/// The user-facing override set. Each `…On` flag gates its value.
struct StatusBarConfig: Equatable, Codable {
    var carrierOn = false
    var carrier = ""
    var secondaryCarrierOn = false
    var secondaryCarrier = ""
    var timeOn = false
    var time = ""
    var batteryOn = false
    var battery = 100
    var gsmOn = false
    var gsmBars = 4
    var secondaryGsmOn = false
    var secondaryGsmBars = 4
    var wifiOn = false
    var wifiBars = 3
    var breadcrumbOn = false
    var breadcrumb = ""
    var hideVPN = false
    var hideLocation = false
    var hideRotationLock = false
    var hideAlarm = false
    var hideRingerSilence = false
    var hideQuietMode = false

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        carrierOn = try c.decodeIfPresent(Bool.self, forKey: .carrierOn) ?? false
        carrier = try c.decodeIfPresent(String.self, forKey: .carrier) ?? ""
        secondaryCarrierOn = try c.decodeIfPresent(Bool.self, forKey: .secondaryCarrierOn) ?? false
        secondaryCarrier = try c.decodeIfPresent(String.self, forKey: .secondaryCarrier) ?? ""
        timeOn = try c.decodeIfPresent(Bool.self, forKey: .timeOn) ?? false
        time = try c.decodeIfPresent(String.self, forKey: .time) ?? ""
        batteryOn = try c.decodeIfPresent(Bool.self, forKey: .batteryOn) ?? false
        battery = try c.decodeIfPresent(Int.self, forKey: .battery) ?? 100
        gsmOn = try c.decodeIfPresent(Bool.self, forKey: .gsmOn) ?? false
        gsmBars = try c.decodeIfPresent(Int.self, forKey: .gsmBars) ?? 4
        secondaryGsmOn = try c.decodeIfPresent(Bool.self, forKey: .secondaryGsmOn) ?? false
        secondaryGsmBars = try c.decodeIfPresent(Int.self, forKey: .secondaryGsmBars) ?? 4
        wifiOn = try c.decodeIfPresent(Bool.self, forKey: .wifiOn) ?? false
        wifiBars = try c.decodeIfPresent(Int.self, forKey: .wifiBars) ?? 3
        breadcrumbOn = try c.decodeIfPresent(Bool.self, forKey: .breadcrumbOn) ?? false
        breadcrumb = try c.decodeIfPresent(String.self, forKey: .breadcrumb) ?? ""
        hideVPN = try c.decodeIfPresent(Bool.self, forKey: .hideVPN) ?? false
        hideLocation = try c.decodeIfPresent(Bool.self, forKey: .hideLocation) ?? false
        hideRotationLock = try c.decodeIfPresent(Bool.self, forKey: .hideRotationLock) ?? false
        hideAlarm = try c.decodeIfPresent(Bool.self, forKey: .hideAlarm) ?? false
        hideRingerSilence = try c.decodeIfPresent(Bool.self, forKey: .hideRingerSilence) ?? false
        hideQuietMode = try c.decodeIfPresent(Bool.self, forKey: .hideQuietMode) ?? false
    }

    var isEmpty: Bool { self == StatusBarConfig() }

    var hasHiddenIcons: Bool {
        hideVPN || hideLocation || hideRotationLock || hideAlarm || hideRingerSilence || hideQuietMode
    }

    var hasCarrierName: Bool {
        (carrierOn && !carrier.isEmpty) || (secondaryCarrierOn && !secondaryCarrier.isEmpty)
    }

    var hasAnyArchiveOverride: Bool {
        hasCarrierName
            || (timeOn && !time.isEmpty)
            || batteryOn
            || gsmOn
            || secondaryGsmOn
            || wifiOn
            || (breadcrumbOn && !breadcrumb.isEmpty)
            || hasHiddenIcons
    }

    /// Only undo an applied icon override. Incomplete text fields must still
    /// go through validation instead of triggering a restore.
    func restoresLastHiddenIcon(from previous: StatusBarConfig) -> Bool {
        previous.hasHiddenIcons && !hasAnyArchiveOverride
            && !carrierOn && !secondaryCarrierOn && !timeOn && !breadcrumbOn
    }

    func toNative() -> FacetStatusBarConfig {
        var c = FacetStatusBarConfig()
        c.overrideCarrier = carrierOn ? 1 : 0
        c.overrideSecondaryCarrier = secondaryCarrierOn ? 1 : 0
        c.overrideTime = timeOn ? 1 : 0
        c.overrideBattery = batteryOn ? 1 : 0
        c.batteryCapacity = Int32(battery)
        c.overrideGSMBars = gsmOn ? 1 : 0
        c.gsmBars = Int32(gsmBars)
        c.overrideSecondaryGSMBars = secondaryGsmOn ? 1 : 0
        c.secondaryGsmBars = Int32(secondaryGsmBars)
        c.overrideWiFiBars = wifiOn ? 1 : 0
        c.wifiBars = Int32(wifiBars)
        c.overrideBreadcrumb = breadcrumbOn ? 1 : 0
        setCString(carrier, into: &c.carrier)
        setCString(secondaryCarrier, into: &c.secondaryCarrier)
        setCString(time, into: &c.timeText)
        setCString(breadcrumb, into: &c.breadcrumb)
        return c
    }
}

/// Copies a Swift string into a fixed C char array tuple, truncating to fit.
private func setCString<T>(_ s: String, into dest: inout T) {
    withUnsafeMutableBytes(of: &dest) { raw in
        guard let base = raw.baseAddress else { return }
        let cap = raw.count
        memset(base, 0, cap)
        let bytes = Array(s.utf8.prefix(cap - 1))
        bytes.withUnsafeBytes { src in
            if let s = src.baseAddress { memcpy(base, s, bytes.count) }
        }
    }
}

final class StatusBarStore {
    static let shared = StatusBarStore()

    private let fm = FileManager.default
    private let file = "/private/var/mobile/Library/SpringBoard/statusBarOverrides"
    private let archiveFile = StatusBarArchive.path

    /// iOS 27+ reads StatusBarOverrides.archive instead of the classic struct.
    var usesArchive: Bool {
        ProcessInfo.processInfo.isOperatingSystemAtLeast(
            OperatingSystemVersion(majorVersion: 27, minorVersion: 0, patchVersion: 0))
    }
    let accessMethod = "hotd0g · AirBeep shim"

    private var backupURL: URL {
        fm.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Facet/StatusBarBackup/statusBarOverrides")
    }

    private var archiveBackupURL: URL {
        fm.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Facet/StatusBarBackup/StatusBarOverrides.archive")
    }

    var hasBackup: Bool {
        fm.fileExists(atPath: (usesArchive ? archiveBackupURL : backupURL).path)
    }

    /// Snapshots the current override file (via the shim) before the first write.
    private func backupOriginalIfNeeded(_ log: (String) -> Void) throws {
        try fm.createDirectory(at: backupURL.deletingLastPathComponent(),
                               withIntermediateDirectories: true)
        if !fm.fileExists(atPath: backupURL.path) {
            if let data = try Hotd0g.readOptional(file) {
                try data.write(to: backupURL, options: .atomic)
                log("backed up original statusBarOverrides (\(data.count)B)")
            } else {
                try Data().write(to: backupURL, options: .atomic)
                log("no original statusBarOverrides; recorded empty backup")
            }
        }
        if !fm.fileExists(atPath: archiveBackupURL.path) {
            if let data = try Hotd0g.readOptional(archiveFile) {
                try data.write(to: archiveBackupURL, options: .atomic)
                log("backed up original StatusBarOverrides.archive (\(data.count)B)")
            } else {
                try Data().write(to: archiveBackupURL, options: .atomic)
                log("no original StatusBarOverrides.archive; recorded empty backup")
            }
        }
    }

    func apply(_ config: StatusBarConfig, log: (String) -> Void) throws {
        try backupOriginalIfNeeded(log)

        if usesArchive {
            guard config.hasAnyArchiveOverride else {
                throw StatusBarStoreError.io(L("Enable at least one status bar override before applying."))
            }
            guard let data = StatusBarArchive.data(from: config) else {
                throw StatusBarStoreError.io(L("could not build StatusBarOverrides.archive"))
            }
            try Hotd0g.writeCreating(archiveFile, data)
            if let readback = try Hotd0g.readOptional(archiveFile), readback == data {
                log("wrote + verified StatusBarOverrides.archive (\(data.count)B)")
            } else {
                throw StatusBarStoreError.io(L("verification failed: StatusBarOverrides.archive"))
            }
            return
        }

        let data = FacetStatusBarOverrideData(config.toNative())
        try Hotd0g.writeCreating(file, data)
        // Read back to confirm SpringBoard will see our bytes.
        if let readback = try Hotd0g.readOptional(file), readback == data {
            log("wrote + verified statusBarOverrides (\(data.count)B)")
        } else {
            throw StatusBarStoreError.io(L("verification failed: statusBarOverrides"))
        }
    }

    func restore(log: (String) -> Void) throws {
        // Only a successfully read empty marker means there was no original file.
        // Read both backups before changing either destination.
        let classic = try StoredFile.readIfPresent(backupURL)
        let archive = try StoredFile.readIfPresent(archiveBackupURL)
        guard (usesArchive ? archive : classic) != nil else {
            throw CocoaError(.fileReadNoSuchFile)
        }
        if let data = classic {
            if data.isEmpty {
                try Hotd0g.remove(file)
                log("removed statusBarOverrides")
            } else {
                try Hotd0g.writeCreating(file, data)
                log("restored original statusBarOverrides")
            }
        }
        if let data = archive {
            if data.isEmpty {
                // On iOS 27+, systemstatusd keeps the active override in memory and
                // survives NeoSpring. If SpringBoard restarts before a full reboot,
                // SBSystemStatusStatusBarOverridesArchiver reconciles by writing
                // systemstatusd's live override back to StatusBarOverrides.archive
                // (or merging it on top of an empty archive). Remove the archive
                // here and require an immediate full reboot without respringing.
                try Hotd0g.remove(archiveFile)
                log("removed StatusBarOverrides.archive (reboot required; do not respring)")
            } else {
                try Hotd0g.writeCreating(archiveFile, data)
                log("restored original StatusBarOverrides.archive")
            }
        }
    }

    /// Undo only the active archive. A missing backup must fail before any
    /// mutation, and only a successfully read empty marker means "no file".
    func restoreIconArchive(log: (String) -> Void) throws {
        let original = try Data(contentsOf: archiveBackupURL)
        let expected: Data?
        if original.isEmpty {
            try Hotd0g.remove(archiveFile)
            expected = nil
        } else {
            try Hotd0g.writeCreating(archiveFile, original)
            expected = original
        }
        guard try Hotd0g.readOptional(archiveFile) == expected else {
            throw StatusBarStoreError.io(L("verification failed: StatusBarOverrides.archive"))
        }
        log("restored and verified original status bar archive state (reboot required)")
    }

    func diagnostics() -> String {
        var lines: [String] = ["signing: " + Hotd0g.signingSummary()]
        lines.append("connect: " + (Hotd0g.connect() ? "ok" : "failed"))
        lines.append("route: \(usesArchive ? "StatusBarOverrides.archive (iOS 27+)" : "classic struct")")
        do {
            let current = try Hotd0g.readOptional(file)
            lines.append("statusBarOverrides: \(current.map { "\($0.count)B" } ?? "absent") (struct \(FacetStatusBarOverrideDataSize())B)")
        } catch {
            lines.append("statusBarOverrides: read failed (\(error.localizedDescription))")
        }
        do {
            let archive = try Hotd0g.readOptional(archiveFile)
            if let archive {
                let summary: String
                if let names = StatusBarArchive.carrierNames(from: archive) {
                    summary = "carrier=\(names.primary ?? "-")/\(names.secondary ?? "-")"
                } else {
                    summary = "carrier decode failed"
                }
                lines.append("StatusBarOverrides.archive: \(archive.count)B \(summary)")
            } else {
                lines.append("StatusBarOverrides.archive: absent")
            }
        } catch {
            lines.append("StatusBarOverrides.archive: read failed (\(error.localizedDescription))")
        }
        lines.append("backup: \(hasBackup)")
        return lines.joined(separator: "\n")
    }
}

@MainActor
final class StatusBarModel: ObservableObject {
    @Published var config = StatusBarConfig()
    @Published var busy = false
    @Published var busyTitle = ""
    @Published var log: [String] = []
    @Published var alertMessage: String?
    @Published var diagnostics = ""
    /// Controls whether the alert offers NeoSpring respring.
    /// Must stay false after an iOS 27+ restore (respringing causes SpringBoard
    /// to write systemstatusd's cached override back to disk).
    @Published var offerRespring = false

    private var applied = StatusBarConfig()

    /// Persisted as a file instead of UserDefaults: a respring right after
    /// Apply can drop an unsynchronised defaults write, which made the toggles
    /// come back off even though the override had applied.
    private var configURL: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Facet/statusBar-config.json")
    }

    private func loadConfig() -> StatusBarConfig? {
        guard let data = try? Data(contentsOf: configURL),
              let saved = try? JSONDecoder().decode(StatusBarConfig.self, from: data) else { return nil }
        return saved
    }

    private func saveConfig(_ config: StatusBarConfig) {
        try? FileManager.default.createDirectory(at: configURL.deletingLastPathComponent(),
                                                 withIntermediateDirectories: true)
        if let data = try? JSONEncoder().encode(config) {
            try? data.write(to: configURL, options: .atomic)
        }
    }

    var accessMethod: String { StatusBarStore.shared.accessMethod }
    var usesArchive: Bool { StatusBarStore.shared.usesArchive }
    var hasBackup: Bool { StatusBarStore.shared.hasBackup }

    // Saved preferences can outlive the archive or come from a previous encoder.
    var canApply: Bool {
        config != applied || (usesArchive && config.hasCarrierName)
    }

    init() {
        if let saved = loadConfig() {
            config = saved
            applied = saved
        }
    }

    func apply() async {
        guard !busy else { return }
        let desired = config
        let restoringIcons = usesArchive && desired.restoresLastHiddenIcon(from: applied)
        busy = true
        busyTitle = restoringIcons ? L("Restoring…") : L("Applying changes…")
        log = []
        let collector = LineCollector()
        let result: Result<Void, Error> = await Task.detached(priority: .userInitiated) {
            do {
                let store = StatusBarStore.shared
                if restoringIcons {
                    try store.restoreIconArchive(log: { collector.add($0) })
                } else {
                    try store.apply(desired, log: { collector.add($0) })
                }
                return .success(())
            } catch {
                collector.add("❌ \(error.localizedDescription)")
                return .failure(error)
            }
        }.value
        busy = false
        log = collector.snapshot
        switch result {
        case .success:
            applied = desired
            saveConfig(desired)
            if restoringIcons {
                offerRespring = false
                alertMessage = L("Original status bar restored. Restart your device without refreshing SpringBoard.")
                return
            }
            offerRespring = true
            if StatusBarStore.shared.usesArchive {
                alertMessage = L("Status bar overrides written. Refresh SpringBoard to apply. When restoring later, reboot immediately without respringing.")
            } else {
                alertMessage = L("Status bar overrides written. Refresh SpringBoard to apply.")
            }
        case .failure(let error):
            offerRespring = false
            alertMessage = L("Failed: ") + error.localizedDescription
        }
    }

    func restoreOriginal() async {
        guard !busy else { return }
        busy = true; busyTitle = L("Restoring…"); log = []
        let collector = LineCollector()
        let result: Result<Void, Error> = await Task.detached(priority: .userInitiated) {
            do { try StatusBarStore.shared.restore(log: { collector.add($0) }); return .success(()) }
            catch { collector.add("❌ \(error.localizedDescription)"); return .failure(error) }
        }.value
        busy = false
        log = collector.snapshot
        switch result {
        case .success:
            config = StatusBarConfig()
            applied = config
            try? FileManager.default.removeItem(at: configURL)
            if StatusBarStore.shared.usesArchive {
                offerRespring = false
                alertMessage = L("Status bar archive removed. Reboot your device immediately without respringing — respringing causes SpringBoard to write the old override back from systemstatusd.")
            } else {
                offerRespring = true
                alertMessage = L("Status bar restored. Refresh SpringBoard to apply.")
            }
        case .failure(let error):
            offerRespring = false
            alertMessage = L("Failed: ") + error.localizedDescription
        }
    }

    func runDiagnostics() async {
        guard !busy else { return }
        busy = true; busyTitle = L("Running diagnostics…")
        diagnostics = await Task.detached { StatusBarStore.shared.diagnostics() }.value
        busy = false
    }
}
