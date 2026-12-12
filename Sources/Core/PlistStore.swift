// SPDX-License-Identifier: GPL-3.0-only
//
//  PlistStore.swift
//  SpringBoard / global-domain preference keys via cfprefsd.
//
//  These keys go straight through CFPreferences — the same path SpringBoard
//  reads — so there is no hotd0g / siriactionsd XPC involved and nothing to be
//  interrupted (no 4097). cfprefsd persists the value and SpringBoard picks it
//  up after a respring. Which individual keys the OS honors still varies by
//  version, but the write mechanism itself works (e.g. UIStatusBarShowBuildVersion
//  shows the build number in the status bar).
//

import Foundation

enum PlistDomain: String, CaseIterable {
    case springboard = "com.apple.springboard"
    case globalPreferences = ".GlobalPreferences"

    var fileName: String { rawValue + ".plist" }
}

enum PlistStoreError: LocalizedError {
    case io(String)
    var errorDescription: String? {
        switch self {
        case .io(let s): return L("Read/write failed: ") + s
        }
    }
}

final class PlistStore {
    static let shared = PlistStore()

    let accessMethod = "hotd0g · Library/Preferences"
    private let recordKey = "Facet.prefs.written.v1"

    // MARK: - Keys Facet has written (for restore)

    private func recordedKeys(_ domain: PlistDomain) -> [String] {
        let map = UserDefaults.standard.dictionary(forKey: recordKey) as? [String: [String]] ?? [:]
        return map[domain.rawValue] ?? []
    }

    private func recordWritten(_ keys: [String], domain: PlistDomain) {
        var map = UserDefaults.standard.dictionary(forKey: recordKey) as? [String: [String]] ?? [:]
        map[domain.rawValue] = Array(Set(map[domain.rawValue] ?? []).union(keys)).sorted()
        UserDefaults.standard.set(map, forKey: recordKey)
    }

    private func clearRecorded(_ domain: PlistDomain) {
        var map = UserDefaults.standard.dictionary(forKey: recordKey) as? [String: [String]] ?? [:]
        map.removeValue(forKey: domain.rawValue)
        UserDefaults.standard.set(map, forKey: recordKey)
    }

    // MARK: - Direct system plist I/O via hotd0g

    /// Reads the real system preference file under `/private/var/mobile/Library/Preferences/`.
    /// We must NOT use `CFPreferencesCopyAppValue` / `CFPreferencesSetAppValue` for
    /// `com.apple.springboard`, because iOS redirects sandboxed app-domain calls to
    /// the app's own container plist where SpringBoard never reads them.
    func value(forKey key: String, domain: PlistDomain) -> Any? {
        readDiskDictionary(domain)?[key]
    }

    /// Reads the entire preference dictionary once (avoids repeated hotd0g grants during load).
    func dictionary(for domain: PlistDomain) -> [String: Any] {
        readDiskDictionary(domain) ?? [:]
    }

    func allKeys(_ domain: PlistDomain) -> [String] {
        Array(dictionary(for: domain).keys).sorted()
    }

    private func readDiskDictionary(_ domain: PlistDomain) -> [String: Any]? {
        guard (try? Hotd0g.grant("/private/var/mobile/Library")) != nil else { return nil }
        let path = "/private/var/mobile/Library/Preferences/" + domain.fileName
        guard let data = FileManager.default.contents(atPath: path),
              let obj = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil),
              let parsed = obj as? [String: Any] else { return nil }
        return parsed
    }

    func hasBackup(_ domain: PlistDomain) -> Bool {
        !recordedKeys(domain).isEmpty
    }

    // MARK: - Write

    /// Applies `changes` directly to `/private/var/mobile/Library/Preferences/<domain>.plist`.
    /// Always returns `true` (direct-file write) because `cfprefsd` caches preferences in memory
    /// and requires a full device reboot to reload disk edits.
    @discardableResult
    func write(_ domain: PlistDomain, changes: [String: Any?], log: (String) -> Void) throws -> Bool {
        guard !changes.isEmpty else { return false }
        for (key, value) in changes {
            FacetLog.shared.append("[prefs] set \(key) = \(value.map { "\($0)" } ?? "<remove>") in \(domain.fileName)")
        }
        try writeFileFallback(domain, changes: changes, log: log)
        recordWritten(Array(changes.keys), domain: domain)
        return true
    }

    /// Writes the plist file directly after granting `/private/var/mobile/Library`.
    private func writeFileFallback(_ domain: PlistDomain, changes: [String: Any?],
                                   log: (String) -> Void) throws {
        do {
            try Hotd0g.grant("/private/var/mobile/Library")
        } catch {
            throw PlistStoreError.io("Library grant failed: \(error.localizedDescription)")
        }
        let path = "/private/var/mobile/Library/Preferences/" + domain.fileName
        var dict: [String: Any] = [:]
        if let data = FileManager.default.contents(atPath: path),
           let obj = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil),
           let parsed = obj as? [String: Any] {
            dict = parsed
        }
        for (key, value) in changes {
            if let value { dict[key] = value } else { dict.removeValue(forKey: key) }
        }
        guard let data = try? PropertyListSerialization.data(fromPropertyList: dict, format: .binary, options: 0) else {
            throw PlistStoreError.io("could not encode \(domain.fileName)")
        }
        do {
            try data.write(to: URL(fileURLWithPath: path), options: [])
        } catch {
            throw PlistStoreError.io("\(domain.fileName) is not writable: \(error.localizedDescription)")
        }
        let after = (try? PropertyListSerialization.propertyList(
            from: (try? Data(contentsOf: URL(fileURLWithPath: path))) ?? Data(),
            options: [], format: nil) as? [String: Any]) ?? [:]
        for (key, value) in changes {
            if value == nil, after[key] != nil {
                throw PlistStoreError.io("\(key) still present after write")
            }
            if value != nil, after[key] == nil {
                throw PlistStoreError.io("\(key) missing after write")
            }
        }
        FacetLog.shared.append("[prefs] wrote \(changes.count) key(s) directly to \(domain.fileName) — reboot required")
        log("wrote \(changes.count) key(s) directly to \(domain.fileName) (reboot required)")
    }

    // MARK: - Restore

    /// Removes every key Facet wrote to the domain's real system plist.
    /// Always returns `true` (reboot required so `cfprefsd` reloads from disk).
    @discardableResult
    func restore(_ domain: PlistDomain, log: (String) -> Void) throws -> Bool {
        let keys = recordedKeys(domain)
        guard !keys.isEmpty else { return false }
        var removals: [String: Any?] = [:]
        for key in keys { removals.updateValue(Optional<Any>.none, forKey: key) }
        try writeFileFallback(domain, changes: removals, log: log)
        clearRecorded(domain)
        return true
    }

    // MARK: - Diagnostics

    func diagnostics() -> String {
        var lines: [String] = ["access: \(accessMethod)"]
        for domain in PlistDomain.allCases {
            let recorded = recordedKeys(domain)
            lines.append("\(domain.rawValue): written=\(recorded.count)")
            var sample: [String] = []
            for key in recorded.prefix(6) {
                if let v = value(forKey: key, domain: domain) { sample.append("\(key)=\(v)") }
            }
            if !sample.isEmpty { lines.append("   " + sample.joined(separator: ", ")) }
        }
        return lines.joined(separator: "\n")
    }
}
