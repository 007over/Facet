// SPDX-License-Identifier: GPL-3.0-only
//
//  CardStore.swift
//  钱包卡面的读取、写入、缓存失效与备份还原。
//
//  通道：hotd0g（WCLab 2.x 实现）。到 /private/var/mobile/Library 走
//  com.apple.FileProvider.LocalStorage 的 `fid=<inode>` 路由，先用
//  /private/var/mobile 锚点逐级 readdir 求出 inode，再让 siriactionsd 发租约。
//

import Foundation
import UIKit
import CryptoKit

enum CardStoreError: LocalizedError {
    case lease(String)
    case list(String)
    case io(String)
    case noCards

    var errorDescription: String? {
        switch self {
        case .lease(let s): return L("Could not obtain a lease: ") + s
        case .list(let s): return L("Could not list cards: ") + s
        case .io(let s): return L("Read/write failed: ") + s
        case .noCards: return L("No .pkpass found in the Passes directory")
        }
    }
}

final class CardStore {
    static let shared = CardStore()

    private let fm = FileManager.default
    private(set) var cardsRoot: String?
    private(set) var passesRoot: String?
    private(set) var accessMethod = "hotd0g"

    private let candidates = [
        "/private/var/mobile/Library/Passes/Cards",
        "/private/var/mobile/Library/Passes",
    ]

    private var documents: URL {
        fm.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }
    private var baseDirectory: URL {
        documents.appendingPathComponent("CardFace", isDirectory: true)
    }
    private var backupsDirectory: URL {
        baseDirectory.appendingPathComponent("Backups", isDirectory: true)
    }
    private var indexURL: URL {
        baseDirectory.appendingPathComponent("applied.json")
    }

    // MARK: - 租约

    @discardableResult
    func acquire() throws -> String {
        if let root = cardsRoot, fm.fileExists(atPath: root) {
            return root
        }
        var failures: [String] = []
        for candidate in candidates {
            do {
                // Same AirBeep shim the other tools use: one clean XPC client.
                try Hotd0g.grant(candidate)
            } catch {
                failures.append("\(candidate): \(error.localizedDescription)")
                continue
            }
            var root = candidate
            if candidate.hasSuffix("/Passes"),
               fm.fileExists(atPath: candidate + "/Cards") {
                root = candidate + "/Cards"
            }
            var isDir: ObjCBool = false
            guard fm.fileExists(atPath: root, isDirectory: &isDir), isDir.boolValue else {
                failures.append("\(candidate): grant acquired but directory could not be opened")
                continue
            }
            cardsRoot = root
            passesRoot = (root as NSString).deletingLastPathComponent
            accessMethod = "hotd0g · AirBeep shim"
            FacetLog.shared.append("[wallet] grant \(root) via \(accessMethod)")
            return root
        }
        FacetLog.shared.append("[wallet] lease failed: " + failures.joined(separator: " | "))
        throw CardStoreError.lease(failures.joined(separator: " | "))
    }

    // MARK: - 扫描

    func scan() throws -> [WalletCard] {
        let root = try acquire()
        let names: [String]
        do {
            names = try fm.contentsOfDirectory(atPath: root)
        } catch {
            throw CardStoreError.list(error.localizedDescription)
        }
        let applied = loadAppliedIndex()
        var cards: [WalletCard] = []
        for name in names.sorted() where name.hasSuffix(".pkpass") {
            let id = String(name.dropLast(".pkpass".count))
            let dir = root + "/" + name
            let meta = readPassJSON(dir)
            let art = readFirstArt(dir)
            let thumb = art.flatMap(Skins.image(fromArt:)).flatMap { Skins.thumbnail(fromImage: $0) }
            let hash = art.map { Self.digest($0) } ?? "-"
            cards.append(WalletCard(
                id: id,
                directory: dir,
                organization: meta.organization,
                title: meta.title,
                network: meta.network,
                passType: meta.passType,
                thumbnailPNG: thumb,
                appliedAt: applied[id].map { Date(timeIntervalSince1970: $0) },
                artworkHash: hash
            ))
        }
        if cards.isEmpty { throw CardStoreError.noCards }
        FacetLog.shared.append("[wallet] scan: \(cards.count) pass(es) in \(root)")
        for card in cards {
            FacetLog.shared.append("[wallet] \(card.displayName) · \(card.id.prefix(10)) · art=\(card.artworkHash.prefix(10))")
        }
        return cards
    }

    // MARK: - 写入卡面

    struct ApplyResult {
        let written: Int
        let artworkHash: String
        let backupID: String?
    }

    func apply(pngData: Data, to card: WalletCard, log: @escaping (String) -> Void) throws -> ApplyResult {
        let root = try acquire()
        let passDir = root + "/" + card.id + ".pkpass"
        guard fm.fileExists(atPath: passDir) else {
            throw CardStoreError.io("\(passDir) 不存在")
        }
        guard let image = UIImage(data: pngData) else {
            throw CardStoreError.io("图片解码失败")
        }

        let plan = Self.artPlan(in: passDir, image: image, fileManager: fm)
        guard !plan.isEmpty else {
            throw CardStoreError.io("这张卡只有 icon/logo，没有可替换的卡面文件")
        }
        var skins: [String: Data] = [:]
        for item in plan { skins[item.name] = item.data }
        FacetLog.shared.append("[wallet] apply → \(card.displayName)")
        log("按卡内现有文件生成 \(skins.count) 个卡面：\(skins.keys.sorted().joined(separator: ", "))")

        let stamp = Self.stamp()
        let backupID = "\(card.id)-\(stamp)"
        let backupDir = backupsDirectory.appendingPathComponent(backupID, isDirectory: true)
        var entries: [BackupManifest.Entry] = []

        // 1. 备份被覆盖的文件
        try? fm.createDirectory(at: backupDir.appendingPathComponent("files"),
                                withIntermediateDirectories: true)
        for (name, _) in skins.sorted(by: { $0.key < $1.key }) {
            let target = passDir + "/" + name
            let existed = fm.fileExists(atPath: target)
            if existed {
                let stored = "skin__" + name
                do {
                    try fm.copyItem(atPath: target,
                                    toPath: backupDir.appendingPathComponent("files/" + stored).path)
                } catch {
                    throw CardStoreError.io("备份 \(name) 失败：\(error.localizedDescription)")
                }
            }
            entries.append(.init(kind: "skin", target: name, existed: existed, storage: existed ? "skin__" + name : nil))
        }

        // 2. 写入皮肤
        var written = 0
        for (name, data) in skins.sorted(by: { $0.key < $1.key }) {
            let target = passDir + "/" + name
            do {
                try data.write(to: URL(fileURLWithPath: target))
                written += 1
            } catch {
                throw CardStoreError.io("写 \(name) 失败：\(error.localizedDescription)")
            }
        }
        log("已写入 \(written) 个皮肤文件")

        // 3. 失效缓存（AirCard 的做法：把 FrontFace/Preview/PlaceHolder 写成 corrupted）
        let corrupted = Data("corrupted".utf8)
        for ext in [".cache", ".pkcache"] {
            let cacheDir = root + "/" + card.id + ext
            var isDir: ObjCBool = false
            guard fm.fileExists(atPath: cacheDir, isDirectory: &isDir), isDir.boolValue else { continue }
            for leaf in ["FrontFace", "Preview", "PlaceHolder"] {
                let target = cacheDir + "/" + leaf
                let existed = fm.fileExists(atPath: target)
                if existed {
                    let stored = "cache__\(ext)__\(leaf)"
                    try? fm.copyItem(atPath: target,
                                     toPath: backupDir.appendingPathComponent("files/" + stored).path)
                }
                entries.append(.init(kind: "cache", target: "\(ext)|\(leaf)", existed: existed,
                                     storage: existed ? "cache__\(ext)__\(leaf)" : nil))
                try? corrupted.write(to: URL(fileURLWithPath: target))
            }
            log("失效缓存 \(ext)")
        }

        // 4. 回读校验
        var verified = 0
        for (name, expected) in skins {
            let actual = (try? Data(contentsOf: URL(fileURLWithPath: passDir + "/" + name))) ?? Data()
            if actual.count != expected.count {
                throw CardStoreError.io("回读 \(name) 大小不一致：\(actual.count) vs \(expected.count)")
            }
            verified += 1
        }
        let primary = skins["cardBackgroundCombined@3x.png"]
            ?? skins["cardBackgroundCombined@2x.png"]
            ?? skins["cardBackgroundCombined.pdf"]
            ?? skins.first?.value ?? Data()
        let hash = Self.digest(primary)
        log("校验通过 \(verified)/\(skins.count) 个文件 sha256=\(hash.prefix(12))…")

        // 5. 记录备份与索引
        let manifest = BackupManifest(id: backupID, cardID: card.id, cardName: card.displayName,
                                      createdAt: Date().timeIntervalSince1970, direction: "flash",
                                      entries: entries)
        if let data = try? JSONEncoder().encode(manifest) {
            try? data.write(to: backupDir.appendingPathComponent("manifest.json"))
        }
        var index = loadAppliedIndex()
        index[card.id] = Date().timeIntervalSince1970
        saveAppliedIndex(index)
        pruneBackups(cardID: card.id, keep: 8)

        return ApplyResult(written: written, artworkHash: hash, backupID: backupID)
    }

    // MARK: - 备份

    func backups() -> [BackupEntry] {
        guard let dirs = try? fm.contentsOfDirectory(at: backupsDirectory, includingPropertiesForKeys: nil) else {
            return []
        }
        var out: [BackupEntry] = []
        for dir in dirs {
            let manifestURL = dir.appendingPathComponent("manifest.json")
            guard let data = try? Data(contentsOf: manifestURL),
                  let manifest = try? JSONDecoder().decode(BackupManifest.self, from: data) else { continue }
            out.append(BackupEntry(id: manifest.id,
                                   cardID: manifest.cardID,
                                   cardName: manifest.cardName,
                                   createdAt: Date(timeIntervalSince1970: manifest.createdAt),
                                   fileCount: manifest.entries.filter { $0.existed }.count,
                                   direction: manifest.direction))
        }
        return out.sorted { $0.createdAt > $1.createdAt }
    }

    @discardableResult
    func restore(backupID: String, log: @escaping (String) -> Void) throws -> Int {
        let root = try acquire()
        let dir = backupsDirectory.appendingPathComponent(backupID, isDirectory: true)
        let manifestURL = dir.appendingPathComponent("manifest.json")
        guard let data = try? Data(contentsOf: manifestURL),
              let manifest = try? JSONDecoder().decode(BackupManifest.self, from: data) else {
            throw CardStoreError.io("备份清单读不出来")
        }
        let passDir = root + "/" + manifest.cardID + ".pkpass"
        guard fm.fileExists(atPath: passDir) else {
            throw CardStoreError.io("\(passDir) 不在了")
        }
        var restored = 0
        for entry in manifest.entries {
            let storage = entry.storage.flatMap { dir.appendingPathComponent("files/" + $0) }
            if entry.kind == "skin" {
                let target = passDir + "/" + entry.target
                if let storage, fm.fileExists(atPath: storage.path) {
                    try? fm.removeItem(atPath: target)
                    try fm.copyItem(atPath: storage.path, toPath: target)
                    restored += 1
                } else if !entry.existed {
                    try? fm.removeItem(atPath: target)
                }
            } else if entry.kind == "cache" {
                let parts = entry.target.split(separator: "|", maxSplits: 1).map(String.init)
                guard parts.count == 2 else { continue }
                let target = root + "/" + manifest.cardID + parts[0] + "/" + parts[1]
                if let storage, fm.fileExists(atPath: storage.path) {
                    try? fm.removeItem(atPath: target)
                    try fm.copyItem(atPath: storage.path, toPath: target)
                    restored += 1
                } else if !entry.existed {
                    try? fm.removeItem(atPath: target)
                }
            }
        }
        log("还原 \(restored) 个文件")
        var index = loadAppliedIndex()
        index.removeValue(forKey: manifest.cardID)
        saveAppliedIndex(index)
        return restored
    }

    func deleteBackup(backupID: String) {
        try? fm.removeItem(at: backupsDirectory.appendingPathComponent(backupID, isDirectory: true))
    }

    // MARK: - 诊断

    func diagnostics() -> String {
        var lines: [String] = ["signing: " + Hotd0g.signingSummary()]
        lines.append("connect: " + (Hotd0g.connect() ? "ok" : "failed"))
        lines.append("cardsRoot: \(cardsRoot ?? "-")")
        for path in candidates {
            do { try Hotd0g.grant(path); lines.append("grant(\(path)) = ok") }
            catch { lines.append("grant(\(path)) = \(error.localizedDescription)") }
        }
        return lines.joined(separator: "\n")
    }

    // MARK: - 小工具

    private func readPassJSON(_ dir: String) -> (organization: String, title: String, network: String, passType: String) {
        guard let data = fm.contents(atPath: dir + "/pass.json"),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return ("", "", "", "")
        }
        let org = obj["organizationName"] as? String ?? ""
        let logo = obj["logoText"] as? String ?? ""
        let desc = obj["description"] as? String ?? ""
        let passType = obj["passTypeIdentifier"] as? String ?? ""
        var network = ""
        if let payment = obj["paymentInformation"] as? [String: Any] {
            network = payment["network"] as? String ?? ""
        }
        if network.isEmpty, let nfc = obj["nfc"] as? [String: Any] {
            network = nfc["message"] as? String ?? ""
        }
        var title = logo
        if title.isEmpty { title = desc }
        if title.isEmpty { title = org }
        return (org, title, network, passType)
    }

    private struct SkinFile {
        let name: String
        let data: Data
    }

    private enum ArtKind {
        case png(CGSize)
        case pdf
    }

    private static func artKind(for name: String) -> ArtKind? {
        let lower = name.lowercased()
        guard lower.hasSuffix(".png") || lower.hasSuffix(".pdf") else { return nil }
        let stems = ["cardbackgroundcombined", "background", "diffuse", "strip"]
        guard stems.contains(where: { lower.hasPrefix($0) }) else { return nil }
        if lower.hasSuffix(".pdf") { return .pdf }
        if lower.contains("@3x") { return .png(CGSize(width: 1536, height: 969)) }
        if lower.contains("@2x") { return .png(CGSize(width: 1024, height: 646)) }
        return .png(CGSize(width: 512, height: 323))
    }

    /// 卡里实际有哪些卡面文件就生成哪些，避免给 PDF-only 的八达通塞 PNG 反而没用。
    private static func artPlan(in dir: String, image: UIImage, fileManager fm: FileManager) -> [SkinFile] {
        let names = (try? fm.contentsOfDirectory(atPath: dir)) ?? []
        var out: [SkinFile] = []
        for name in names.sorted() {
            guard let kind = artKind(for: name) else { continue }
            switch kind {
            case .png(let size):
                if let data = Skins.png(from: image, size: size) {
                    out.append(SkinFile(name: name, data: data))
                }
            case .pdf:
                out.append(SkinFile(name: name, data: Skins.pdf(from: image)))
            }
        }
        return out
    }

    private static let artNames = [
        "cardBackgroundCombined@3x.png",
        "cardBackgroundCombined@2x.png",
        "cardBackgroundCombined.png",
        "cardBackgroundCombined.pdf",
        "strip@3x.png",
        "strip@2x.png",
        "strip.png",
        "strip.pdf",
        "background@3x.png",
        "background@2x.png",
        "background.png",
        "background.pdf",
        "diffuse@3x.png",
        "diffuse@2x.png",
        "diffuse.png",
    ]

    private func readFirstArt(_ dir: String) -> Data? {
        for name in Self.artNames {
            if let data = fm.contents(atPath: dir + "/" + name), !data.isEmpty { return data }
        }
        return nil
    }

    private func loadAppliedIndex() -> [String: TimeInterval] {
        guard let data = try? Data(contentsOf: indexURL),
              let map = try? JSONDecoder().decode([String: TimeInterval].self, from: data) else { return [:] }
        return map
    }

    private func saveAppliedIndex(_ map: [String: TimeInterval]) {
        try? fm.createDirectory(at: baseDirectory, withIntermediateDirectories: true)
        if let data = try? JSONEncoder().encode(map) {
            try? data.write(to: indexURL)
        }
    }

    private func pruneBackups(cardID: String, keep: Int) {
        let all = backups().filter { $0.cardID == cardID }
        for entry in all.dropFirst(keep) {
            deleteBackup(backupID: entry.id)
        }
    }

    private static func digest(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    private static func stamp() -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyyMMdd-HHmmss"
        return f.string(from: Date())
    }
}

struct BackupManifest: Codable {
    struct Entry: Codable {
        let kind: String      // skin / cache
        let target: String
        let existed: Bool
        let storage: String?
    }
    let id: String
    let cardID: String
    let cardName: String
    let createdAt: TimeInterval
    let direction: String
    let entries: [Entry]
}
