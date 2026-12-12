// SPDX-License-Identifier: GPL-3.0-only
//
//  Hotd0g.swift
//  Swift wrapper over the AirBeep hotd0g shim (Hotd0gShim.{h,m}).
//
//  The shim reconnects after an interrupted/invalidated XPC connection and
//  writes files in place with open(O_WRONLY|O_TRUNC) instead of Foundation's
//  atomic temp-file + rename, which the granted sandbox extension does not
//  always cover. Facet's status-bar and call-tone tools go through it.
//

import Foundation
import Darwin

enum Hotd0gError: LocalizedError {
    case xpc(String)
    case access(String)
    case io(String)

    var errorDescription: String? {
        switch self {
        case .xpc(let s): return L("Could not reach the helper service: ") + s
        case .access(let s): return L("Could not obtain access: ") + s
        case .io(let s): return L("Read/write failed: ") + s
        }
    }
}

enum Hotd0g {
    // MARK: - Dictionary helpers

    private static func dict(_ value: Any?) -> [String: Any] {
        if let d = value as? [String: Any] { return d }
        if let d = value as? NSDictionary {
            var out: [String: Any] = [:]
            for (k, v) in d { if let k = k as? String { out[k] = v } }
            return out
        }
        return [:]
    }

    private static func check(_ result: [String: Any]) throws {
        if result["ok"] as? Bool == true { return }
        let stage = result["stage"] as? String ?? "?"
        let detail = result["detail"] as? String ?? "unknown"
        switch stage {
        case "connect", "interrupted", "timeout": throw Hotd0gError.xpc(detail)
        case "open", "read", "write": throw Hotd0gError.io(detail)
        default: throw Hotd0gError.access(detail)
        }
    }

    // MARK: - Connection

    @discardableResult
    static func connect() -> Bool {
        dict(hd_connect())["ok"] as? Bool == true
    }

    static func grant(_ path: String) throws {
        try check(dict(hd_grant_path(path)))
    }

    // MARK: - File I/O

    /// Reads a whole file, or nil when it does not exist.
    static func readOptional(_ path: String) throws -> Data? {
        let result = dict(hd_read_file(path))
        if result["ok"] as? Bool == true { return result["data"] as? Data ?? Data() }
        if (result["errnoValue"] as? NSNumber)?.int32Value == ENOENT { return nil }
        try check(result)
        return nil
    }

    /// Writes in place. The file must already exist (open without O_CREAT).
    static func write(_ path: String, _ data: Data) throws {
        try check(dict(hd_write_file(path, data)))
    }

    /// Writes, creating the file if needed: grant the parent directory, then
    /// open with O_CREAT. The consumed sandbox extension is process-wide, so the
    /// Darwin open here sees the same access the shim's own writes do.
    static func writeCreating(_ path: String, _ data: Data) throws {
        let dir = (path as NSString).deletingLastPathComponent
        try grant(dir)
        try openWriteCreate(path, data, regrantDir: dir)
    }

    private static func openWriteCreate(_ path: String, _ data: Data, regrantDir dir: String) throws {
        var fd = open(path, O_CREAT | O_WRONLY | O_TRUNC, 0o644)
        if fd < 0, errno == EACCES || errno == EPERM {
            try grant(dir)
            fd = open(path, O_CREAT | O_WRONLY | O_TRUNC, 0o644)
        }
        guard fd >= 0 else {
            throw Hotd0gError.io(String(cString: strerror(errno)) + " (open)")
        }
        defer { close(fd) }
        var ok = true
        data.withUnsafeBytes { raw in
            var remaining = raw.count
            var base = raw.baseAddress
            while remaining > 0 {
                let n = Darwin.write(fd, base, remaining)
                if n <= 0 { ok = false; break }
                remaining -= n
                base = base?.advanced(by: n)
            }
        }
        fsync(fd)
        if !ok { throw Hotd0gError.io(String(cString: strerror(errno)) + " (write)") }
    }

    /// Removes a file after granting its parent directory.
    static func remove(_ path: String) throws {
        let dir = (path as NSString).deletingLastPathComponent
        try grant(dir)
        if unlink(path) != 0, errno != ENOENT {
            throw Hotd0gError.io(String(cString: strerror(errno)) + " (unlink)")
        }
    }

    // MARK: - Immutable flag

    static func isLocked(_ path: String) -> Bool? {
        let result = dict(hd_file_flags(path))
        guard result["ok"] as? Bool == true else { return nil }
        return (result["locked"] as? NSNumber)?.boolValue
    }

    static func setLocked(_ path: String, _ locked: Bool) throws {
        try check(dict(hd_set_file_locked(path, locked)))
    }

    // MARK: - Diagnostics / logging

    static func signingSummary() -> String {
        dict(hd_signing_info())["summary"] as? String ?? "unknown"
    }

    /// True when the signature's application-identifier belongs to another app.
    /// siriactionsd refuses such clients with 4097 on the first message, which
    /// looks like a permission bug but is really a signing-profile mismatch.
    static func bundleMismatch() -> Bool {
        (dict(hd_signing_info())["bundleMismatch"] as? NSNumber)?.boolValue ?? false
    }

    private static var loggerInstalled = false
    static func installLogger() {
        guard !loggerInstalled else { return }
        loggerInstalled = true
        hd_set_logger { _, message in
            guard let message else { return }
            FacetLog.shared.append("[hotd0g] " + String(cString: message))
        }
    }
}
