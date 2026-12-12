// SPDX-License-Identifier: GPL-3.0-only
//
//  ToneStore.swift
//  Silence the call-recording disclosure tones, with backup / restore / lock.
//
//  Approach and the silent tone assets come from LinkPass888/AirBeep (GPL-3.0),
//  which in turn credits YiHoooong/AirliftSilence. The disclosure tones live in
//  /private/var/mobile/Library/CallServices/Greetings/default, reached through
//  the same hotd0g Library route as the Wallet card files.
//

import Foundation

enum ToneStoreError: LocalizedError {
    case lease(String)
    case io(String)
    case missingBackup
    case missingAsset
    case locked

    var errorDescription: String? {
        switch self {
        case .lease(let s): return L("Could not obtain access: ") + s
        case .io(let s): return L("Read/write failed: ") + s
        case .missingBackup: return L("No original tone backup is available.")
        case .missingAsset: return L("The bundled silent tones are missing.")
        case .locked: return L("The tone files are locked. Unlock them first.")
        }
    }
}

struct ToneFileSpec {
    let name: String
    let systemPath: String
    let resource: String
    let ext: String
    let optional: Bool
}

final class ToneStore {
    static let shared = ToneStore()

    private let fm = FileManager.default
    let accessMethod = "hotd0g · AirBeep shim"

    let files: [ToneFileSpec] = [
        ToneFileSpec(name: "StartDisclosureWithTone.m4a",
                     systemPath: "/private/var/mobile/Library/CallServices/Greetings/default/StartDisclosureWithTone.m4a",
                     resource: "AirBeepStartSilence", ext: "m4a", optional: false),
        ToneFileSpec(name: "StartDisclosure.caf",
                     systemPath: "/private/var/mobile/Library/CallServices/Greetings/default/StartDisclosure.caf",
                     resource: "AirBeepStartSilence", ext: "caf", optional: true),
        ToneFileSpec(name: "StopDisclosure.caf",
                     systemPath: "/private/var/mobile/Library/CallServices/Greetings/default/StopDisclosure.caf",
                     resource: "AirBeepStopSilence", ext: "caf", optional: false),
    ]

    private var backupDir: URL {
        fm.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Facet/ToneBackups", isDirectory: true)
    }

    // MARK: - State

    var hasBackup: Bool {
        files.contains { !$0.optional && fm.fileExists(atPath: backupDir.appendingPathComponent($0.name).path) }
    }

    private func silentData(_ spec: ToneFileSpec) -> Data? {
        guard let url = Bundle.main.url(forResource: spec.resource, withExtension: spec.ext) else { return nil }
        return try? Data(contentsOf: url)
    }

    /// True when every present, readable tone equals the bundled silence.
    func isSilenced() -> Bool {
        var sawOne = false
        for spec in files {
            let current = try? Hotd0g.readOptional(spec.systemPath)
            guard let bytes = current ?? nil else {
                if spec.optional { continue }
                return false
            }
            guard let silent = silentData(spec) else { return false }
            sawOne = true
            if bytes != silent { return false }
        }
        return sawOne
    }

    func isLocked() -> Bool {
        for spec in files {
            if Hotd0g.isLocked(spec.systemPath) == true { return true }
        }
        return false
    }

    // MARK: - Operations

    private func backupIfNeeded(_ log: (String) -> Void) throws {
        try fm.createDirectory(at: backupDir, withIntermediateDirectories: true)
        for spec in files {
            let dest = backupDir.appendingPathComponent(spec.name)
            if fm.fileExists(atPath: dest.path) { continue }
            guard let data = try Hotd0g.readOptional(spec.systemPath) else {
                continue // absent (optional tone or not shipped)
            }
            try data.write(to: dest, options: .atomic)
            log("backed up \(spec.name)")
        }
    }

    func silence(log: (String) -> Void) throws {
        FacetLog.shared.append("[tones] silence requested")
        if isLocked() { throw ToneStoreError.locked }
        try backupIfNeeded(log)
        for spec in files {
            guard (try Hotd0g.readOptional(spec.systemPath)) != nil else {
                if spec.optional { continue }
                throw ToneStoreError.io(spec.name + " " + L("is missing"))
            }
            guard let silent = silentData(spec) else {
                if spec.optional { continue }
                throw ToneStoreError.missingAsset
            }
            try Hotd0g.write(spec.systemPath, silent)
            if try Hotd0g.readOptional(spec.systemPath) != silent {
                throw ToneStoreError.io(L("verification failed: ") + spec.name)
            }
            log("silenced \(spec.name)")
        }
    }

    func restore(log: (String) -> Void) throws {
        FacetLog.shared.append("[tones] restore requested")
        if isLocked() { throw ToneStoreError.locked }
        // Check every available original before starting a potentially partial restore.
        var originals: [(ToneFileSpec, Data)] = []
        var missing: [String] = []
        for spec in files {
            let src = backupDir.appendingPathComponent(spec.name)
            guard let data = try StoredFile.readIfPresent(src), !data.isEmpty else {
                if !spec.optional || fm.fileExists(atPath: src.path) {
                    missing.append(spec.name)
                }
                continue
            }
            originals.append((spec, data))
        }
        guard !originals.isEmpty else {
            throw ToneStoreError.missingBackup
        }
        for (spec, data) in originals {
            try Hotd0g.write(spec.systemPath, data)
            guard try Hotd0g.readOptional(spec.systemPath) == data else {
                throw ToneStoreError.io(L("verification failed: ") + spec.name)
            }
            log("restored \(spec.name)")
        }
        // Older versions may have saved only some originals. Keep those recoverable.
        if !missing.isEmpty {
            throw ToneStoreError.io(missing.joined(separator: ", ") + " " + L("is missing"))
        }
    }

    func setLocked(_ locked: Bool, log: (String) -> Void) throws {
        for spec in files {
            let present = ((try? Hotd0g.readOptional(spec.systemPath)) ?? nil) != nil
            guard present else { continue }
            try Hotd0g.setLocked(spec.systemPath, locked)
            log("\(locked ? "locked" : "unlocked") \(spec.name)")
        }
    }

    func diagnostics() -> String {
        var lines: [String] = ["signing: " + Hotd0g.signingSummary()]
        lines.append("connect: " + (Hotd0g.connect() ? "ok" : "failed"))
        for spec in files {
            let present = ((try? Hotd0g.readOptional(spec.systemPath)) ?? nil) != nil
            lines.append("\(spec.name): present=\(present)")
        }
        lines.append("silenced=\(isSilenced()) locked=\(isLocked()) backup=\(hasBackup)")
        return lines.joined(separator: "\n")
    }
}

@MainActor
final class ToneModel: ObservableObject {
    @Published var silenced: Bool?
    @Published var locked: Bool?
    @Published var busy = false
    @Published var busyTitle = ""
    @Published var log: [String] = []
    @Published var alertMessage: String?

    var accessMethod: String { ToneStore.shared.accessMethod }
    var hasBackup: Bool { ToneStore.shared.hasBackup }

    func refresh() async {
        guard !busy else { return }
        let store = ToneStore.shared
        let snap: (Bool, Bool) = await Task.detached { (store.isSilenced(), store.isLocked()) }.value
        silenced = snap.0
        locked = snap.1
    }

    private func run(_ title: String, _ body: @escaping (@escaping (String) -> Void) throws -> Void,
                     success: String) async {
        guard !busy else { return }
        busy = true; busyTitle = title; log = []
        let collector = LineCollector(tag: "tones")
        let result: Result<Void, Error> = await Task.detached(priority: .userInitiated) {
            do { try body { collector.add($0) }; return .success(()) }
            catch { collector.add("❌ \(error.localizedDescription)"); return .failure(error) }
        }.value
        busy = false
        log = collector.snapshot
        switch result {
        case .success: alertMessage = success
        case .failure(let error): alertMessage = L("Failed: ") + error.localizedDescription
        }
        await refresh()
    }

    func silence() async {
        await run(L("Silencing tones…"),
                  { log in try ToneStore.shared.silence(log: log) },
                  success: L("The recording tones are now silent."))
    }

    func restore() async {
        await run(L("Restoring tones…"),
                  { log in try ToneStore.shared.restore(log: log) },
                  success: L("The original recording tones were restored."))
    }

    func setLocked(_ value: Bool) async {
        await run(value ? L("Locking files…") : L("Unlocking files…"),
                  { log in try ToneStore.shared.setLocked(value, log: log) },
                  success: value ? L("Tone files locked.") : L("Tone files unlocked."))
    }
}
