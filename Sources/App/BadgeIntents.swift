// SPDX-License-Identifier: GPL-3.0-only
//
//  BadgeIntents.swift
//  Shortcuts (AppIntents) & Control Widget actions for clearing all Home Screen
//  app badges or a single chosen app's badge, with optional SpringBoard refresh.
//

import AppIntents
import Foundation

extension Notification.Name {
    static let facetTriggerRespring = Notification.Name("Facet.triggerRespring")
}

enum RespringBridge {
    private static let lock = NSLock()
    private static var pending = false

    static func request() {
        lock.lock()
        pending = true
        lock.unlock()
        DispatchQueue.main.async {
            NotificationCenter.default.post(name: .facetTriggerRespring, object: nil)
        }
    }

    static func consumePending() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        let wasPending = pending
        pending = false
        return wasPending
    }
}

struct BadgeAppEntity: AppEntity {
    static var typeDisplayRepresentation = TypeDisplayRepresentation(name: "App")
    static var defaultQuery = BadgeAppEntityQuery()

    let id: String
    let displayName: String

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(displayName)", subtitle: "\(id)")
    }
}

struct BadgeAppEntityQuery: EntityStringQuery {
    private func loadAll() async -> [BadgeAppEntity] {
        await Task.detached(priority: .userInitiated) {
            let items = (try? BadgeStore.shared.loadBadges { _ in }) ?? []
            return items.map { BadgeAppEntity(id: $0.bundleID, displayName: $0.displayName) }
        }.value
    }

    func entities(for identifiers: [String]) async throws -> [BadgeAppEntity] {
        let all = await loadAll()
        let map = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })
        return identifiers.map { id in
            map[id] ?? BadgeAppEntity(id: id, displayName: id.split(separator: ".").last.map(String.init) ?? id)
        }
    }

    func entities(matching string: String) async throws -> [BadgeAppEntity] {
        let all = await loadAll()
        let q = string.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return all }
        return all.filter {
            $0.displayName.localizedCaseInsensitiveContains(q) ||
            $0.id.localizedCaseInsensitiveContains(q)
        }
    }

    func suggestedEntities() async throws -> [BadgeAppEntity] {
        await loadAll()
    }
}

struct RefreshSpringBoardIntent: AppIntent {
    static var title: LocalizedStringResource = "Refresh SpringBoard"
    static var description = IntentDescription("Reload the home screen to apply system changes")
    static var openAppWhenRun: Bool = true

    @MainActor
    func perform() async throws -> some IntentResult {
        RespringBridge.request()
        return .result()
    }
}

struct ClearAllBadgesIntent: AppIntent {
    static var title: LocalizedStringResource = "Clear All App Badges"
    static var description = IntentDescription("Clears all Home Screen red notification badges.")
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult & ProvidesDialog {
        try await Task.detached(priority: .userInitiated) {
            try BadgeStore.shared.clearAllBadges { line in
                Task { @MainActor in
                    FacetLog.shared.append("[intent:badges] \(line)")
                }
            }
        }.value

        return .result(dialog: IntentDialog(stringLiteral: L("All badges cleared. Refresh SpringBoard to apply (or force-restart if they don't clear).")))
    }
}

struct ClearBadgesAndRespringIntent: AppIntent {
    static var title: LocalizedStringResource = "Clear Badges & Respring"
    static var description = IntentDescription("Clears all badges or a single app's badge, then refreshes SpringBoard.")
    static var openAppWhenRun: Bool = true

    @Parameter(title: "App", description: "Leave empty to clear all apps.")
    var app: BadgeAppEntity?

    init() {}

    init(app: BadgeAppEntity?) {
        self.app = app
    }

    static var parameterSummary: some ParameterSummary {
        Summary("Clear badge for \(\.$app) and respring")
    }

    func perform() async throws -> some IntentResult {
        let targetID = app?.id
        try await Task.detached(priority: .userInitiated) {
            if let targetID, !targetID.isEmpty {
                try BadgeStore.shared.setBadge("", for: targetID) { line in
                    Task { @MainActor in
                        FacetLog.shared.append("[intent:badges] \(line)")
                    }
                }
            } else {
                try BadgeStore.shared.clearAllBadges { line in
                    Task { @MainActor in
                        FacetLog.shared.append("[intent:badges] \(line)")
                    }
                }
            }
        }.value

        await MainActor.run {
            RespringBridge.request()
        }
        return .result()
    }
}

#if !WIDGET_EXTENSION
struct ClearAppBadgeIntent: AppIntent {
    static var title: LocalizedStringResource = "Clear App Badge"
    static var description = IntentDescription("Clears the Home Screen red notification badge for a single app.")
    static var openAppWhenRun: Bool = false

    @Parameter(title: "App")
    var app: BadgeAppEntity

    static var parameterSummary: some ParameterSummary {
        Summary("Clear badge for \(\.$app)")
    }

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let bundleID = app.id
        try await Task.detached(priority: .userInitiated) {
            try BadgeStore.shared.setBadge("", for: bundleID) { line in
                Task { @MainActor in
                    FacetLog.shared.append("[intent:badges] \(line)")
                }
            }
        }.value

        return .result(dialog: IntentDialog(stringLiteral: L("Badge updated. Refresh SpringBoard to apply (or force-restart if it doesn't update).")))
    }
}

struct FacetShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: ClearBadgesAndRespringIntent(),
            phrases: [
                "Clear badges and respring in \(.applicationName)"
            ],
            shortTitle: "Clear Badges & Respring",
            systemImageName: "bell.slash.circle"
        )
        AppShortcut(
            intent: ClearAllBadgesIntent(),
            phrases: [
                "Clear all app badges in \(.applicationName)",
                "Clear badges with \(.applicationName)"
            ],
            shortTitle: "Clear All App Badges",
            systemImageName: "bell.slash"
        )
        AppShortcut(
            intent: ClearAppBadgeIntent(),
            phrases: [
                "Clear app badge in \(.applicationName)"
            ],
            shortTitle: "Clear App Badge",
            systemImageName: "app.badge"
        )
        AppShortcut(
            intent: RefreshSpringBoardIntent(),
            phrases: [
                "Refresh SpringBoard in \(.applicationName)",
                "Respring with \(.applicationName)"
            ],
            shortTitle: "Refresh SpringBoard",
            systemImageName: "arrow.triangle.2.circlepath"
        )
    }
}
#endif
