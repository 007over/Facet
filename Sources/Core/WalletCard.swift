// SPDX-License-Identifier: GPL-3.0-only
//
//  WalletCard.swift
//  从 /private/var/mobile/Library/Passes/Cards 里读到的一张钱包卡。
//

import Foundation

struct WalletCard: Identifiable, Hashable {
    let id: String            // pass id / 文件名（不含 .pkpass）
    let directory: String     // 绝对路径
    var organization: String
    var title: String
    var network: String
    var passType: String
    var thumbnailPNG: Data?
    var appliedAt: Date?      // 本 App 写入过的时间
    var artworkHash: String   // 当前卡面 @3x 的短哈希，用于确认写没写进去

    var displayName: String {
        if !title.isEmpty { return title }
        if !organization.isEmpty { return organization }
        return id
    }

    var subtitle: String {
        var parts: [String] = []
        if !organization.isEmpty { parts.append(organization) }
        if !network.isEmpty { parts.append(network) }
        if appliedAt != nil { parts.append("已换卡面") }
        return parts.joined(separator: " · ")
    }
}

struct BackupEntry: Identifiable, Hashable {
    let id: String            // 目录名
    let cardID: String
    let cardName: String
    let createdAt: Date
    let fileCount: Int
    let direction: String     // flash / restore
}
